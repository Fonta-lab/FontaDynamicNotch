import AppKit
import Observation
import os

private let log = Logger(subsystem: "com.fonta.dynamicnotch", category: "nowplaying")

/// Whatever the Mac is playing, from any app or browser (what Control Center shows).
@MainActor @Observable
final class NowPlayingService: MusicPlayer {
    static let shared = NowPlayingService()

    /// macOS doesn't let the helper work (an update can break it). Never switches source by itself.
    private(set) var isBroken = false
    /// What the current player accepts; the other buttons are dimmed.
    private var commands: Set<Int> = []
    private var knowsShuffle = false
    private var knowsRepeat = false

    @ObservationIgnored private var helper: NowPlayingHelper?
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var last: NowPlayingSnapshot?
    @ObservationIgnored private var artworkVersion = 0
    @ObservationIgnored private var confirmTask: Task<Void, Never>?
    @ObservationIgnored private var checkTask: Task<Void, Never>?

    private override init() { super.init() }

    private enum Command {
        static let play = 0, pause = 1, playPause = 2, next = 4, previous = 5, seek = 24, repeats = 25, shuffle = 26
    }

    override var notice: MusicNotice? {
        isBroken ? MusicNotice(text: "Now Playing isn't working", button: "Try Again") : nil
    }

    override func resolveNotice() {
        guard isActive else { return }
        stop()
        start()
    }

    override func can(_ control: MusicControl) -> Bool {
        switch control {
        case .playPause: !commands.isDisjoint(with: [Command.play, Command.pause, Command.playPause])
        case .next: commands.contains(Command.next)
        case .previous: commands.contains(Command.previous)
        case .seek: commands.contains(Command.seek)
        case .shuffle: knowsShuffle && commands.contains(Command.shuffle)
        case .repeats: knowsRepeat && commands.contains(Command.repeats)
        }
    }

    // MARK: Lifecycle

    override func start() {
        guard !isActive else { return }
        super.start()
        isBroken = false
        isRunning = true
        listen()
    }

    override func stop() {
        super.stop()
        helper?.stop()
        helper = nil
        confirmTask?.cancel()
        checkTask?.cancel()
        last = nil
        artworkVersion = 0
        commands = []
        isBroken = false
    }

    private func listen() {
        let id = UUID()
        listenID = id
        // The main queue keeps the updates in order.
        let h = NowPlayingHelper { snapshot in
            DispatchQueue.main.async { MainActor.assumeIsolated { NowPlayingService.shared.received(snapshot, from: id) } }
        } onExit: {
            DispatchQueue.main.async { MainActor.assumeIsolated { NowPlayingService.shared.helperEnded(id) } }
        }
        helper = h
        startedAt = Date()
        do { try h.start() } catch {
            log.error("helper didn't start: \(error.localizedDescription, privacy: .public)")
            fail()
            return
        }
        checkTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, last?.track == nil { await checkItWorks() }
        }
    }

    /// Which helper the updates come from, so a stopped one can't report any more.
    @ObservationIgnored private var listenID: UUID?

    private func helperEnded(_ id: UUID) {
        guard isActive, id == listenID else { return }
        log.error("helper ended by itself")
        // After working for a while it gets another chance; failing right away means it can't work.
        if Date().timeIntervalSince(startedAt) > 30 { listen() } else { fail() }
    }

    private func fail() {
        stop()
        // Still the selected source, just not working: the notch and Settings say so.
        super.start()
        isBroken = true
    }

    /// Silence can mean "nothing is playing" or "macOS blocks us". Checked once per macOS version.
    private func checkItWorks() async {
        let key = "nowPlayingCheckedOn", version = ProcessInfo.processInfo.operatingSystemVersionString
        guard UserDefaults.standard.string(forKey: key) != version else { return }
        let works = await NowPlayingHelper.works()
        guard isActive, !Task.isCancelled else { return }
        log.notice("check: \(works ? "works" : "blocked", privacy: .public)")
        if works { UserDefaults.standard.set(version, forKey: key) } else if last?.track == nil { fail() }
    }

    // MARK: Updates

    private func received(_ s: NowPlayingSnapshot, from id: UUID) {
        guard isActive, id == listenID else { return }
        last = s
        confirmTask?.cancel()
        apply(s)
    }

    private func apply(_ s: NowPlayingSnapshot) {
        let newState: PlayerState = s.track == nil ? .stopped : s.playing ? .playing : .paused
        let sameTrack = s.track?.id == track?.id
        syncPosition(s.position, at: s.positionDate, rate: s.rate, newState: newState, sameTrack: sameTrack)
        state = newState
        if track != s.track { track = s.track }
        commands = s.commands
        knowsShuffle = s.shuffling != nil
        knowsRepeat = s.repeating != nil
        shuffling = s.shuffling ?? false
        repeating = s.repeating ?? false
        updatePauseExpiry()
        if s.artworkVersion != artworkVersion || !sameTrack { updateArtwork(s) }
    }

    private func updateArtwork(_ s: NowPlayingSnapshot) {
        artworkVersion = s.artworkVersion
        artworkTask?.cancel()
        guard let track = s.track else { setArtwork(nil); return }
        artworkTask = Task {
            if let data = s.artwork {
                let r = await ArtworkLoader.shared.load(id: "\(track.id)|\(s.artworkVersion)", data: data)
                if !Task.isCancelled { setArtwork(r) }
            } else {
                // The cover usually follows a moment after the title: keep the old one until then.
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled { setArtwork(nil) }
            }
        }
    }

    // MARK: Commands

    override func playPause() {
        guard can(.playPause) else { return }
        // Some websites (YouTube) only take "play" and "pause", not the combined command.
        let wanted = isPlaying ? Command.pause : Command.play
        flipPlayState()
        send(["send", "\(commands.contains(wanted) ? wanted : Command.playPause)"])
    }

    override func nextTrack() { if can(.next) { send(["send", "\(Command.next)"]) } }
    override func previousTrack() { if can(.previous) { send(["send", "\(Command.previous)"]) } }

    override func seek(to seconds: Double) {
        guard can(.seek) else { return }
        anchor(seconds, rate: last?.rate == 0 ? 1 : last?.rate ?? 1)
        send(["seek", "\(Int(seconds * 1_000_000))"])
    }

    override func toggleShuffle() {
        guard can(.shuffle) else { return }
        shuffling.toggle()
        send(["shuffle", shuffling ? "3" : "1"])
    }

    override func toggleRepeat() {
        guard can(.repeats) else { return }
        repeating.toggle()
        send(["repeat", repeating ? "3" : "1"])
    }

    private func send(_ arguments: [String]) {
        log.notice("command: \(arguments.joined(separator: " "), privacy: .public)")
        NowPlayingHelper.send(arguments)
        // The buttons react at once. If the player does nothing, no update comes: show the truth again.
        confirmTask?.cancel()
        confirmTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled, isActive, let last { apply(last) }
        }
    }
}
