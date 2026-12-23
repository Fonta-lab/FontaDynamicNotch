import AppKit
import Observation
import os

private let log = Logger(subsystem: "com.fonta.dynamicnotch", category: "player")

/// Now playing + transport for an app with AppleScript (Spotify, Music). Event-driven: it updates on
/// the app's own change notification and on launch/quit; it never polls while the notch is closed.
@MainActor @Observable
class ScriptedPlayer: MusicPlayer {
    private(set) var permissionDenied = false

    @ObservationIgnored let app: ScriptedApp
    @ObservationIgnored let scripting: PlayerScripting
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private var artworkTrackID: String?
    @ObservationIgnored private var lastCommand = Date.distantPast

    init(app: ScriptedApp) {
        self.app = app
        scripting = PlayerScripting(app: app)
    }

    override var notice: MusicNotice? {
        if !isRunning { return MusicNotice(text: "\(app.name) isn't open", button: "Open \(app.name)") }
        if permissionDenied { return MusicNotice(text: "\(app.name) control isn't allowed", button: "Allow \(app.name) control") }
        return nil
    }

    override func resolveNotice() {
        if !isRunning {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else { return }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Lifecycle

    override func start() {
        guard !isActive else { return }
        super.start()
        isRunning = app.isRunning
        let ws = NSWorkspace.shared.notificationCenter, id = app.bundleID
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ handler: @escaping @Sendable (Notification) -> Void) {
            observers.append((center, center.addObserver(forName: name, object: nil, queue: .main, using: handler)))
        }
        observe(ws, NSWorkspace.didLaunchApplicationNotification) { [weak self] n in
            let launched = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if launched == id { self?.appLaunched() } }
        }
        observe(ws, NSWorkspace.didTerminateApplicationNotification) { [weak self] n in
            let quit = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if quit == id { self?.appQuit() } }
        }
        observe(DistributedNotificationCenter.default(), Notification.Name(app.changeNotification)) { [weak self] n in
            let change = PlayerChange(n.userInfo ?? [:])
            log.notice("playback notification: \(change.state, privacy: .public)")
            MainActor.assumeIsolated { self?.playbackChanged(change) }
        }
        if isRunning { refresh() }
    }

    override func stop() {
        for (center, o) in observers { center.removeObserver(o) }
        observers = []
        permissionDenied = false
        artworkTrackID = nil
        super.stop()
    }

    private func appLaunched() {
        isRunning = true
        refresh()
    }

    private func appQuit() {
        isRunning = false
        apply(PlayerSnapshot(state: .stopped, position: 0, shuffling: shuffling, repeating: repeating, track: nil))
    }

    func playbackChanged(_ change: PlayerChange) {
        isRunning = app.isRunning
        // Players post "Stopped" while quitting: never script them then, or they could relaunch.
        if change.state == "stopped" || !isRunning {
            state = .stopped
            updatePauseExpiry()
            return
        }
        // Apply what the notification already tells us, then fetch the rest (artwork, shuffle, repeat).
        let newState: PlayerState = change.state == "playing" ? .playing : .paused
        if let pos = change.position {
            syncPosition(pos, newState: newState, sameTrack: change.trackID == nil || change.trackID == track?.id)
        } else if newState != state {
            anchor(currentPosition())
        }
        state = newState
        updatePauseExpiry()
        refresh()
    }

    // MARK: Refresh

    override func refresh() {
        guard isActive else { return }
        guard app.isRunning else { isRunning = false; return }
        Task {
            let result = await scripting.run(app.readState, parse: app.parseState)
            guard isActive else { return }
            handle(result)
        }
    }

    override func checkPosition() {
        guard isActive, isPlaying, app.isRunning else { return }
        let asked = Date()
        // Right after a click the player may still answer with the old position.
        guard asked.timeIntervalSince(lastCommand) > 1 else { return }
        Task {
            guard case .success(let position?) = await scripting.run(app.readPosition, parse: { $0.descriptorType == typeNull ? nil : $0.doubleValue }),
                  isActive, isPlaying, lastCommand < asked else { return }
            syncPosition(position, newState: .playing, sameTrack: true)
        }
    }

    private func handle(_ result: Result<PlayerSnapshot, PlayerScriptError>) {
        switch result {
        case .success(let snap):
            log.notice("read ok: \(self.app.name, privacy: .public) state=\(snap.state.rawValue, privacy: .public) track=\(snap.track?.name ?? "nil", privacy: .public)")
            permissionDenied = false
            apply(snap)
        case .failure(.permissionDenied):
            log.notice("read: permission denied")
            permissionDenied = true
        case .failure(.notRunning):
            log.notice("read: not running")
            isRunning = false
        case .failure(let e):
            log.error("read failed: \(String(describing: e), privacy: .public)")
        }
    }

    func apply(_ s: PlayerSnapshot) {
        syncPosition(s.position, newState: s.state, sameTrack: s.track?.id == track?.id)
        state = s.state
        shuffling = s.shuffling
        repeating = s.repeating
        if track != s.track { track = s.track }
        updatePauseExpiry()
        loadArtworkIfNeeded()
    }

    // MARK: Artwork

    /// How this app hands over its covers.
    func fetchArtwork(for track: MusicTrack) async -> ArtworkResult? { nil }

    private func loadArtworkIfNeeded() {
        guard let track else {
            artworkTrackID = nil
            artworkTask?.cancel()
            setArtwork(nil)
            return
        }
        guard track.id != artworkTrackID else { return }
        artworkTrackID = track.id
        artworkTask?.cancel()
        artworkTask = Task {
            let result = await fetchArtwork(for: track)
            guard !Task.isCancelled, artworkTrackID == track.id else { return }
            setArtwork(result)
        }
    }

    // MARK: Commands

    override func playPause() {
        flipPlayState()
        send("playpause")
    }

    override func nextTrack() { send("next track") }

    override func previousTrack() {
        // Past the first few seconds the same song restarts, and no notification is posted for it:
        // move the bar back now and read the real position right after.
        if currentPosition() > 3 { anchor(0) }
        send(app.previous, refreshAfter: true)
    }

    override func seek(to seconds: Double) {
        anchor(seconds)
        send(String(format: "set player position to %.3f", seconds), cache: false)
    }

    override func toggleShuffle() {
        shuffling.toggle()
        send(app.setShuffle(shuffling), refreshAfter: true)
    }

    override func toggleRepeat() {
        repeating.toggle()
        send(app.setRepeat(repeating), refreshAfter: true)
    }

    private func send(_ name: String, cache: Bool = true, refreshAfter: Bool = false) {
        log.notice("command pressed: \(name, privacy: .public)")
        guard app.isRunning else { isRunning = false; return }
        lastCommand = Date()
        Task {
            let r = await scripting.command("tell application \"\(app.name)\" to \(name)", cache: cache)
            guard isActive else { return }
            switch r {
            case .failure(.permissionDenied):
                log.notice("command \(name, privacy: .public): permission denied")
                permissionDenied = true
            case .failure(let e):
                log.error("command \(name, privacy: .public) failed: \(String(describing: e), privacy: .public)")
            case .success:
                log.notice("command \(name, privacy: .public): ok")
            }
            // Shuffle/repeat don't post a playback notification, so read back the real value.
            if refreshAfter {
                try? await Task.sleep(for: .milliseconds(300))
                refresh()
            }
        }
    }
}

/// The useful parts of a player's change notification.
struct PlayerChange: Sendable {
    let state: String
    let position: Double?
    let trackID: String?
    let name: String
    let artist: String
    let album: String
    /// Seconds.
    let duration: Double

    init(_ info: [AnyHashable: Any]) {
        state = (info["Player State"] as? String)?.lowercased() ?? ""
        position = info["Playback Position"] as? Double
        trackID = info["Track ID"] as? String
        name = info["Name"] as? String ?? ""
        artist = info["Artist"] as? String ?? ""
        album = info["Album"] as? String ?? ""
        duration = ((info["Total Time"] as? NSNumber)?.doubleValue ?? 0) / 1000
    }
}
