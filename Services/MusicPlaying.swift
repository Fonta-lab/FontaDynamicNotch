import AppKit

/// What the views need from a music player: what's playing, and the controls. The preview in
/// Settings uses `SampleMusic`, so it can show a song without one playing.
@MainActor
protocol MusicPlaying: AnyObject {
    var isRunning: Bool { get }
    var permissionDenied: Bool { get }
    var isPlaying: Bool { get }
    /// Playing, or paused for less than the "paused music stays visible" setting.
    var isMusicActive: Bool { get }
    var track: SpotifyTrack? { get }
    var shuffling: Bool { get }
    var repeating: Bool { get }
    var artwork: NSImage? { get }
    var artworkColor: RGBColor? { get }
    func currentPosition(at date: Date) -> Double
    func refresh()
    func playPause()
    func nextTrack()
    func previousTrack()
    func seek(to seconds: Double)
    func toggleShuffle()
    func toggleRepeat()
    func openSpotify()
    func openAutomationSettings()
}

extension SpotifyService: MusicPlaying {}

/// A made-up song for the preview when nothing is playing. Its controls do nothing.
@MainActor
final class SampleMusic: MusicPlaying {
    static let shared = SampleMusic()
    let isRunning = true, permissionDenied = false, isPlaying = true, isMusicActive = true
    let shuffling = true, repeating = false
    let track: SpotifyTrack? = SpotifyTrack(id: "sample", name: "Sample Song", artist: "Sample Artist", album: "",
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
    func currentPosition(at date: Date) -> Double { 78 }
    func refresh() {}
    func playPause() {}
    func nextTrack() {}
    func previousTrack() {}
    func seek(to seconds: Double) {}
    func toggleShuffle() {}
    func toggleRepeat() {}
    func openSpotify() {}
    func openAutomationSettings() {}
}
