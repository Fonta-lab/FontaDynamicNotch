import SwiftUI

/// What sits beside the closed notch (SPEC §4.1): the album cover on the left; on the right the
/// running time (if the timer or stopwatch is running) or the music bars.
struct ClosedWingsView: View {
    let model: NotchViewModel
    let settings: AppSettings
    let coverNamespace: Namespace.ID
    private var spotify: SpotifyService { .shared }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchFloating) private var floating

    var body: some View {
        let g = model.geometry
        let theme = model.theme
        let h = g.closedHeight
        let left = g.leftWing(model.leftWingWidth)
        let right = g.rightWing(model.rightWingWidth)
        // Each item sits as far from the wing's outer side as from the bottom edge.
        ZStack(alignment: .topLeading) {
            if model.leftWingWidth > 0 {
                let side = max(12, h - 10)
                let inset = (h - side) / 2
                CoverImage(image: spotify.artwork, radius: theme.coverRadiusClosed)
                    // Matched before the size is fixed, so the cover itself grows and shrinks
                    // between this spot and the open cover (not just a box around it).
                    .modifier(CoverMatch(namespace: coverNamespace))
                    .frame(width: side, height: side)
                    .position(x: left.minX + inset + side / 2, y: h / 2)
                    // With floating widgets the small cover stays fully visible while it shrinks
                    // back from the big one, so the cover itself is seen going into the notch.
                    .transition(floating ? .identity : .opacity)
            }
            switch model.rightWingContent {
            case .bars:
                let bars = WingLayout.bars(height: h, count: settings.musicBarCount)
                MusicBarsView(count: bars.count, speed: settings.musicBarSpeed, color: barColor(theme), playing: spotify.isPlaying,
                              animated: !reduceMotion)
                    .frame(width: bars.width, height: bars.height)
                    .position(x: right.maxX - bars.inset - bars.width / 2, y: h / 2)
                    .transition(.opacity)
            case .time:
                // The digits' visible height is the font's cap height, so that's what we measure from.
                let inset = (h - ClosedTimeView.capHeight) / 2
                ClosedTimeView(theme: theme) { model.closedTimeLength = $0 }
                    .frame(width: max(10, right.width - inset), height: h, alignment: .trailing)
                    .position(x: right.maxX - inset - (right.width - inset) / 2, y: h / 2)
                    .transition(.opacity)
            case .none:
                EmptyView()
            }
        }
    }

    private func barColor(_ theme: Theme) -> Color {
        if settings.musicBarsUseArtworkColor, let c = spotify.artworkColor { return c.lightenedForBars.color }
        return theme.accent
    }
}

/// The running time in the closed right wing: the timer ending first, otherwise the running
/// stopwatch (without centiseconds). Updates once a second, only while visible.
struct ClosedTimeView: View {
    let theme: Theme
    /// Reports the text's length when it changes, so the wing can resize.
    var onLength: (Int) -> Void = { _ in }
    /// Title 3 (15 pt on macOS); its cap height is what the wing centres.
    static let capHeight = NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .title3).pointSize,
                                             weight: .semibold).capHeight
    private static let font = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.preferredFont(forTextStyle: .title3).pointSize, weight: .semibold)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if let text = Self.text(at: ctx.date) {
                Text(text)
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                    .fixedSize()
                    .onChange(of: text.count, initial: true) { _, n in onLength(n) }
            }
        }
    }

    /// Width of the time as drawn (digits all have the same width).
    static func textWidth(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    @MainActor static func text(at date: Date) -> String? {
        if let end = TimerStore.shared.runningEndDate { return TimeFormat.countdown(end.timeIntervalSince(date)) }
        if StopwatchStore.shared.isRunning { return StopwatchFormat.coarse(StopwatchStore.shared.elapsed(at: date)) }
        return nil
    }
}

/// Links the closed and open covers so the cover moves between them (not with Reduce Motion).
struct CoverMatch: ViewModifier {
    let namespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.matchedGeometryEffect(id: CoverImage.matchID, in: namespace)
        }
    }
}

/// Album cover with a placeholder when there is no artwork.
struct CoverImage: View {
    /// The closed and open covers share this id, so the cover moves between them.
    static let matchID = "cover"
    let image: NSImage?
    let radius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(Color.white.opacity(0.12))
                Image(systemName: "music.note").foregroundStyle(.white.opacity(0.5))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Size of the music bars in the closed wing, shared by the wing's width and the drawing.
enum WingLayout {
    struct Bars { let count: Int; let width: CGFloat; let height: CGFloat; let inset: CGFloat }

    static func bars(height h: CGFloat, count: Int) -> Bars {
        let n = min(8, max(3, count))
        let barsH = max(8, h - 16)
        return Bars(count: n, width: CGFloat(n) * 5 - 2, height: barsH, inset: (h - barsH) / 2)
    }
}
