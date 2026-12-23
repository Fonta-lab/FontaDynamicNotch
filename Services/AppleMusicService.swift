import AppKit

/// Apple's Music app, through its AppleScript interface.
@MainActor
final class AppleMusicService: ScriptedPlayer {
    static let shared = AppleMusicService()

    /// What the last notification said, for streamed songs and radio that the script can't read.
    private var lastChange: PlayerChange?

    private init() {
        super.init(app: ScriptedApp(
            name: "Music", bundleID: "com.apple.Music",
            changeNotification: "com.apple.Music.playerInfo",
            readState: Self.readState, parseState: { Self.parseState($0) },
            previous: "back track",   // like the app's own button: restarts the song, or goes back near its start
            setShuffle: { "set shuffle enabled to \($0)" },
            setRepeat: { "set song repeat to \($0 ? "all" : "off")" }))
    }

    override func stop() {
        lastChange = nil
        super.stop()
    }

    override func playbackChanged(_ change: PlayerChange) {
        lastChange = change
        super.playbackChanged(change)
        // Stopped in Music means there's no song any more.
        if change.state == "stopped" {
            apply(PlayerSnapshot(state: .stopped, position: 0, shuffling: shuffling, repeating: repeating, track: nil))
        }
    }

    override func apply(_ s: PlayerSnapshot) {
        var s = s
        if s.track == nil, s.state != .stopped, let c = lastChange, c.state != "stopped", !c.name.isEmpty {
            s.track = MusicTrack(id: "\(c.name)|\(c.artist)|\(c.album)", name: c.name, artist: c.artist, album: c.album, duration: c.duration)
        }
        super.apply(s)
    }

    /// Streamed songs often have no cover for scripts, or only a moment later. Then ask the Now
    /// Playing helper, which gets it from macOS. Without either, the placeholder shows.
    override func fetchArtwork(for track: MusicTrack) async -> ArtworkResult? {
        for wait in [0, 1.2] {
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled { return nil }
            if case .success(let data?) = await scripting.run(Self.readCover, parse: { $0.data.isEmpty ? nil : $0.data }),
               let r = await ArtworkLoader.shared.load(id: track.id, data: data) { return r }
        }
        if Task.isCancelled { return nil }
        guard let data = await NowPlayingHelper.cover(bundleID: app.bundleID, title: track.name) else { return nil }
        return await ArtworkLoader.shared.load(id: track.id, data: data)
    }

    nonisolated private static let readCover = """
    tell application "Music" to return raw data of artwork 1 of current track
    """

    nonisolated private static let readState = """
    tell application "Music"
      set vPlaying to true
      if player state is stopped then return {"stopped"}
      if player state is paused then set vPlaying to false
      set vPos to 0
      set vShuffle to false
      set vRepeat to false
      set vID to ""
      set vName to ""
      set vArtist to ""
      set vAlbum to ""
      set vDur to 0
      try
        set vPos to player position
      end try
      try
        set vShuffle to shuffle enabled
        set vRepeat to (song repeat is not off)
      end try
      try
        set vTrack to current track
        set vName to name of vTrack
        set vID to persistent ID of vTrack
        set vArtist to artist of vTrack
        set vAlbum to album of vTrack
        set vDur to duration of vTrack
      end try
      if vPlaying then
        set vState to "playing"
      else
        set vState to "paused"
      end if
      return {vState, vPos, vShuffle, vRepeat, vID, vName, vArtist, vAlbum, vDur}
    end tell
    """

    /// Reads typed values from the returned list, so decimal commas in the user's locale don't matter.
    nonisolated private static func parseState(_ d: NSAppleEventDescriptor) -> PlayerSnapshot {
        func item(_ i: Int) -> NSAppleEventDescriptor? { d.numberOfItems >= i ? d.atIndex(i) : nil }
        func text(_ i: Int) -> String { item(i)?.stringValue ?? "" }
        var track: MusicTrack?
        if !text(6).isEmpty {
            track = MusicTrack(id: text(5).isEmpty ? "\(text(6))|\(text(7))|\(text(8))" : text(5), name: text(6), artist: text(7), album: text(8),
                               duration: item(9)?.doubleValue ?? 0)
        }
        return PlayerSnapshot(state: PlayerState(rawValue: text(1)) ?? .stopped,
                              position: item(2)?.doubleValue ?? 0,
                              shuffling: item(3)?.booleanValue ?? false,
                              repeating: item(4)?.booleanValue ?? false,
                              track: track)
    }
}
