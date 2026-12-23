import AppKit

/// Spotify, through its AppleScript interface. It hands over covers as web addresses.
@MainActor
final class SpotifyService: ScriptedPlayer {
    static let shared = SpotifyService()

    private init() {
        super.init(app: ScriptedApp(
            name: "Spotify", bundleID: "com.spotify.client",
            changeNotification: "com.spotify.client.PlaybackStateChanged",
            readState: Self.readState, parseState: { Self.parseState($0) },
            previous: "previous track",
            setShuffle: { "set shuffling to \($0)" },
            setRepeat: { "set repeating to \($0)" }))
    }

    override func fetchArtwork(for track: MusicTrack) async -> ArtworkResult? {
        guard let url = track.artworkURL else { return nil }
        return await ArtworkLoader.shared.load(id: track.id, url: url)
    }

    nonisolated private static let readState = """
    tell application "Spotify"
      set vState to player state as string
      set vPos to 0
      try
        set vPos to player position
      end try
      set vShuffle to shuffling
      set vRepeat to repeating
      set vID to ""
      set vName to ""
      set vArtist to ""
      set vAlbum to ""
      set vDur to 0
      set vArt to ""
      try
        set vTrack to current track
        set vID to id of vTrack
        set vName to name of vTrack
        set vArtist to artist of vTrack
        set vAlbum to album of vTrack
        set vDur to duration of vTrack
        set vArt to artwork url of vTrack
      end try
      return {vState, vPos, vShuffle, vRepeat, vID, vName, vArtist, vAlbum, vDur, vArt}
    end tell
    """

    /// Reads typed values from the returned list, so decimal commas in the user's locale don't matter.
    nonisolated private static func parseState(_ d: NSAppleEventDescriptor) -> PlayerSnapshot {
        func item(_ i: Int) -> NSAppleEventDescriptor? { d.numberOfItems >= i ? d.atIndex(i) : nil }
        let stateText = item(1)?.stringValue ?? "stopped"
        let state = PlayerState(rawValue: stateText) ?? (stateText.contains("play") ? .playing : stateText.contains("paus") ? .paused : .stopped)
        let id = item(5)?.stringValue ?? ""
        var track: MusicTrack?
        if !id.isEmpty {
            track = MusicTrack(id: id,
                                 name: item(6)?.stringValue ?? "",
                                 artist: item(7)?.stringValue ?? "",
                                 album: item(8)?.stringValue ?? "",
                                 duration: (item(9)?.doubleValue ?? 0) / 1000,
                                 artworkURL: URL(string: item(10)?.stringValue ?? ""))
        }
        return PlayerSnapshot(state: state,
                               position: item(2)?.doubleValue ?? 0,
                               shuffling: item(3)?.booleanValue ?? false,
                               repeating: item(4)?.booleanValue ?? false,
                               track: track)
    }
}
