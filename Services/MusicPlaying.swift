import AppKit

/// The song (or video) being played, whichever app plays it.
struct MusicTrack: Equatable, Sendable {
    var id: String
    var name: String
    var artist: String
    var album: String
    var duration: Double        // seconds, 0 when unknown (live radio)
    var artworkURL: URL?
}

enum PlayerState: String, Sendable {
    case stopped, playing, paused
}

/// The player's buttons. Not every app supports all of them.
enum MusicControl: Sendable {
    case playPause, next, previous, seek, shuffle, repeats
}

/// Shown instead of the song when the source can't be used, with a button that helps.
struct MusicNotice: Equatable {
    let text: String
    let button: String
}

/// What the views need from a music source: what's playing, and the controls. The views only know
/// this, never which app it is. The preview in Settings uses `SampleMusic`, so it can show a song
/// without one playing.
@MainActor
protocol MusicPlaying: AnyObject {
    var isRunning: Bool { get }
    var notice: MusicNotice? { get }
    var isPlaying: Bool { get }
    /// Playing, or paused for less than the "paused music stays visible" setting.
    var isMusicActive: Bool { get }
    var track: MusicTrack? { get }
    var shuffling: Bool { get }
    var repeating: Bool { get }
    var artwork: NSImage? { get }
    var artworkColor: RGBColor? { get }
    func can(_ control: MusicControl) -> Bool
    func currentPosition(at date: Date) -> Double
    /// Reads everything again.
    func refresh()
    /// Quick check for jumps the player doesn't announce (the keyboard's "previous" restarting a song).
    func checkPosition()
    func playPause()
    func nextTrack()
    func previousTrack()
    func seek(to seconds: Double)
    func toggleShuffle()
    func toggleRepeat()
    /// The notice's button: opens the app, or the right page of System Settings.
    func resolveNotice()
}

/// A made-up song for the preview when nothing is playing. Its controls do nothing.
@MainActor
final class SampleMusic: MusicPlaying {
    static let shared = SampleMusic()
    let isRunning = true, isPlaying = true, isMusicActive = true
    let notice: MusicNotice? = nil
    let shuffling = true, repeating = false
    let track: MusicTrack? = MusicTrack(id: "sample", name: "Sample Song", artist: "Sample Artist", album: "",
                                        duration: 214, artworkURL: nil)
    let artworkColor: RGBColor? = RGBColor(r: 0.86, g: 0.33, b: 0.24)
    let artwork: NSImage? = NSImage(size: NSSize(width: 300, height: 300), flipped: false) { r in
        NSGradient(colors: [NSColor(srgbRed: 0.98, green: 0.62, blue: 0.27, alpha: 1),
                            NSColor(srgbRed: 0.86, green: 0.28, blue: 0.26, alpha: 1),
                            NSColor(srgbRed: 0.40, green: 0.14, blue: 0.38, alpha: 1)])?.draw(in: r, angle: -60)
        NSColor.white.withAlphaComponent(0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 95, y: 105, width: 110, height: 110)).fill()
        return true
    }
    private init() {}
    func can(_ control: MusicControl) -> Bool { true }
    func currentPosition(at date: Date) -> Double { 78 }
    func refresh() {}
    func checkPosition() {}
    func playPause() {}
    func nextTrack() {}
    func previousTrack() {}
    func seek(to seconds: Double) {}
    func toggleShuffle() {}
    func toggleRepeat() {}
    func resolveNotice() {}
}
