import SwiftUI

/// What sits beside the closed notch (SPEC §4.1): the album cover on the left; on the right the
/// running time (if the timer or stopwatch is running) or the music bars.
struct ClosedWingsView: View {
    let model: NotchViewModel
    let settings: AppSettings
    let coverNamespace: Namespace.ID
    @Environment(\.notchMusic) private var previewMusic
    private var music: any MusicPlaying { previewMusic ?? MusicHub.shared.current }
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
                ClosedCover(image: music.artwork, radius: theme.coverRadiusClosed, paused: !music.isPlaying)
                    // Matched before the size is fixed, so the cover itself grows and shrinks
                    // between this spot and the open cover (not just a box around it).
                    .modifier(CoverMatch(namespace: coverNamespace))
                    .frame(width: side, height: side)
                    .position(x: left.minX + inset + side / 2, y: h / 2)
                    // With floating widgets the small cover stays fully visible while it shrinks
                    // back from the big one, so the cover itself is seen going into the notch.
                    .transition(floating && settings.visibleWidgets.contains(.media) ? .identity : .opacity)
            }
            switch model.rightWingContent {
            case .bars:
                let bars = WingLayout.bars(height: h, count: settings.musicBarCount)
                MusicBarsView(count: bars.count, speed: settings.musicBarSpeed, color: barColor(theme), playing: music.isPlaying,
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
        if settings.musicBarsUseArtworkColor, let c = music.artworkColor { return c.lightenedForBars.color }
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
    /// Opening the Widget style, the cover lands without the Open spring's bounce: it travels much
    /// further than anything else, so the bounce made it slide past its place and back (v0.7.1).
    var landsStill = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else if landsStill {
            // Only the move: the paused cover's own shrink keeps its spring.
            content.transaction {
                if $0.animation != nil { $0.animation = SettingsStore.shared.settings.animations.open.settled.animation }
            } body: {
                $0.matchedGeometryEffect(id: CoverImage.matchID, in: namespace)
            }
        } else {
            content.matchedGeometryEffect(id: CoverImage.matchID, in: namespace)
        }
    }
}

/// The paused cover's smaller size (v0.7), and the gentle spring to and from it.
enum PausedCover {
    static let scale: CGFloat = 0.85
    static var animation: Animation {
        Motion.reduceMotion ? Motion.reducedFade : .spring(response: 0.5, dampingFraction: 0.72)
    }
}

/// The open cover: shrinks around its centre while the music is paused. It starts full size and then
/// shrinks, so growing out of the closed notch looks the same whether or not the music plays.
/// (The scale is inside CoverMatch, so the frame that moves between the two covers never changes.)
struct OpenCover: View {
    let radius: CGFloat
    let side: CGFloat
    let namespace: Namespace.ID
    @Environment(\.notchMusic) private var previewMusic
    private var music: any MusicPlaying { previewMusic ?? MusicHub.shared.current }
    @Environment(\.notchFloating) private var floating
    @State private var shrunk = false

    var body: some View {
        let hasTrack = music.track != nil && music.isRunning
        let paused = hasTrack && !music.isPlaying
        CoverImage(image: hasTrack ? music.artwork : nil, radius: radius)
            .scaleEffect(shrunk ? PausedCover.scale : 1)
            .modifier(CoverMatch(namespace: namespace, landsStill: floating))
            .frame(width: side, height: side)
            .onAppear { if paused { set(true) } }
            .onChange(of: paused) { _, on in set(on) }
    }

    private func set(_ on: Bool) { withAnimation(PausedCover.animation) { shrunk = on } }
}

/// The small cover beside the closed notch, always full size. Closing while paused it starts from the
/// open cover's smaller size, so the cover doesn't jump.
private struct ClosedCover: View {
    let image: NSImage?
    let radius: CGFloat
    @State private var scale: CGFloat

    init(image: NSImage?, radius: CGFloat, paused: Bool) {
        self.image = image
        self.radius = radius
        _scale = State(initialValue: paused ? PausedCover.scale : 1)
    }

    var body: some View {
        CoverImage(image: image, radius: radius)
            .scaleEffect(scale)
            .onAppear {
                withAnimation(SettingsStore.shared.settings.animations.close.animation) { scale = 1 }
            }
    }
}

/// Album cover with a placeholder when there is no artwork. Pictures that aren't square (video
/// thumbnails) are shown whole, inside the same square.
struct CoverImage: View {
    /// The closed and open covers share this id, so the cover moves between them.
    static let matchID = "cover"
    let image: NSImage?
    let radius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                let narrow = min(image.size.width, image.size.height) / max(1, image.size.width, image.size.height)
                let square = narrow > 0.9
                Image(nsImage: image).resizable().interpolation(.high)
                    .aspectRatio(square ? 1 : nil, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: square ? radius : radius * narrow, style: .continuous))
            } else {
                Rectangle().fill(Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                Image(systemName: "music.note").foregroundStyle(.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)   // always the full square, for the open/close animation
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
