import AppKit
import Observation

/// What every music source has in common: the state the views show, the progress clock and the
/// "paused music stays visible" timeout. The sources fill it in and send the commands.
@MainActor @Observable
class MusicPlayer: MusicPlaying {
    var isRunning = false
    var state: PlayerState = .stopped
    var track: MusicTrack?
    var shuffling = false
    var repeating = false
    var artwork: NSImage?
    var artworkColor: RGBColor?
    /// True once the music has been paused for longer than the "paused music stays visible" setting.
    private(set) var pausedExpired = false

    // Progress interpolation anchor
    private var position: Double = 0
    private var positionDate = Date()
    /// Playback speed (videos can play faster than 1×).
    private var rate: Double = 1

    /// False while another source is selected: late answers are then ignored.
    @ObservationIgnored private(set) var isActive = false
    @ObservationIgnored private var pausedSince: Date?
    @ObservationIgnored private var pauseExpiryWork: DispatchWorkItem?
    @ObservationIgnored var artworkTask: Task<Void, Never>?

    var isPlaying: Bool { state == .playing }

    /// "Music active" (SPEC §4.1): running and playing, or paused for less than the setting.
    var isMusicActive: Bool {
        guard isRunning, track != nil else { return false }
        return state == .playing || (state == .paused && !pausedExpired)
    }

    // MARK: For the sources

    var notice: MusicNotice? { nil }
    func can(_ control: MusicControl) -> Bool { true }
    func start() { isActive = true }
    /// Stops all work and forgets everything, so nothing stale shows when it's selected again.
    func stop() {
        isActive = false
        artworkTask?.cancel()
        artworkTask = nil
        isRunning = false
        state = .stopped
        track = nil
        artwork = nil
        artworkColor = nil
        shuffling = false
        repeating = false
        anchor(0)
        updatePauseExpiry()
    }
    func refresh() {}
    func checkPosition() {}
    func playPause() {}
    func nextTrack() {}
    func previousTrack() {}
    func seek(to seconds: Double) {}
    func toggleShuffle() {}
    func toggleRepeat() {}
    func resolveNotice() {}

    // MARK: Progress

    /// Current playback position, interpolated locally while playing.
    func currentPosition(at date: Date = Date()) -> Double {
        var p = position
        if state == .playing { p += date.timeIntervalSince(positionDate) * rate }
        let duration = track?.duration ?? 0
        return min(max(0, p), duration > 0 ? duration : max(0, p))
    }

    func anchor(_ seconds: Double, at date: Date = Date(), rate: Double = 1) {
        position = seconds
        positionDate = date
        self.rate = rate
    }

    /// Takes the reported position. While the same track keeps playing, small differences are
    /// ignored: the answer arrives a little late (the script takes time), so adopting it every 5 s
    /// nudged the progress knob backwards each time. Real jumps (seek, track change, pause, play)
    /// are always taken. Call it before changing `state`.
    func syncPosition(_ reported: Double, at date: Date = Date(), rate newRate: Double = 1, newState: PlayerState, sameTrack: Bool) {
        let now = Date()
        let expected = reported + (newState == .playing ? now.timeIntervalSince(date) * newRate : 0)
        let keepGliding = sameTrack && state == .playing && newState == .playing && newRate == rate
            && abs(expected - currentPosition(at: now)) < Self.positionTolerance
        guard !keepGliding else { return }
        anchor(reported, at: date, rate: newRate)
    }

    /// Seconds of drift tolerated before the local progress clock is corrected.
    private static let positionTolerance: Double = 1.0

    /// Flips play/pause right away, so the button reacts instantly; the source confirms it later.
    func flipPlayState() {
        anchor(currentPosition(), rate: rate == 0 ? 1 : rate)
        state = state == .playing ? .paused : .playing
        updatePauseExpiry()
    }

    // MARK: Paused timeout

    func updatePauseExpiry() {
        pauseExpiryWork?.cancel()
        pauseExpiryWork = nil
        guard state == .paused else {
            pausedSince = nil
            pausedExpired = false
            return
        }
        let since = pausedSince ?? Date()
        pausedSince = since
        let limit = SettingsStore.shared.settings.pausedMusicVisibleMinutes * 60
        let remaining = limit - Date().timeIntervalSince(since)
        if remaining <= 0 {
            pausedExpired = true
            return
        }
        pausedExpired = false
        // One-shot timer, only while paused.
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.pausedExpired = true } }
        pauseExpiryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: work)
    }

    // MARK: Artwork

    func setArtwork(_ result: ArtworkResult?) {
        artwork = result.map { NSImage(cgImage: $0.image, size: .zero) }
        artworkColor = result?.color
    }
}
