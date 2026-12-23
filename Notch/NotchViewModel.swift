import Foundation
import Observation

/// Reasons the open notch must not close when the mouse leaves (SPEC §4.2).
enum CloseBlocker: String, Hashable, Sendable {
    case mouseDown = "mouse button held"
    case contextMenu = "right-click menu"
    case alarm = "alarm ringing"        // M6
    case outputList = "output list"     // M4
    case fileDrag = "file drag"         // M8
}

/// Per-screen state that the SwiftUI notch view draws.
@MainActor @Observable
final class NotchViewModel {
    var geometry: NotchGeometry
    /// The selected theme as the chosen style draws it; changes apply live.
    var theme: Theme { ThemeStore.shared.current.styled(style) }
    var style: AppStyle { SettingsStore.shared.settings.appStyle }
    /// The preview in Settings: always the Home tab, never the alarm, sample content when there's none.
    let isPreview: Bool
    /// What's playing.
    var music: any MusicPlaying {
        isPreview && !MusicHub.shared.current.isMusicActive ? SampleMusic.shared : MusicHub.shared.current
    }
    /// Preview: the widget being dragged and where it starts in the row.
    var draggedWidget: (widget: NotchWidget, x: CGFloat)?
    var screenName: String
    var isBuiltin: Bool
    /// False when the lid is closed (no built-in display anywhere).
    var builtinScreenPresent = true
    var showFakeNotchWhenIdle: Bool
    var showDebugOverlay: Bool
    var isFullscreenHidden = false
    var isMouseInside = false
    var isOpen = false
    var tab: NotchTab = .home
    var closeBlockers: Set<CloseBlocker> = []
    /// Bumped when the user clicks outside the notch, so popups (output list) close.
    var dismissToken = 0
    @ObservationIgnored var blockerHandler: ((CloseBlocker, Bool) -> Void)?
    /// The mouse inside the open notch, for hover highlights (see NotchPointer).
    @ObservationIgnored let pointer = NotchPointer()
    @ObservationIgnored let swipes = SwipeRouter()
    /// Widget style: where the top-bar pills are now (panel coordinates), measured by the top bar.
    @ObservationIgnored var leftPill = CGRect.zero { didSet { if leftPill != oldValue { onPillsMoved?() } } }
    @ObservationIgnored var rightPill = CGRect.zero { didSet { if rightPill != oldValue { onPillsMoved?() } } }
    /// Tells the controller to check again what's under a mouse that isn't moving.
    @ObservationIgnored var onPillsMoved: (() -> Void)?

    init(geometry: NotchGeometry, screenName: String, isBuiltin: Bool, settings: AppSettings, isPreview: Bool = false) {
        self.isPreview = isPreview
        self.geometry = geometry
        self.screenName = screenName
        self.isBuiltin = isBuiltin
        self.showFakeNotchWhenIdle = settings.showFakeNotchWhenIdle
        self.showDebugOverlay = settings.showDebugOverlay
    }

    // MARK: Open area

    /// What's shown under the top bar: in Widget the row of widgets, or the wider Files tab / alarm.
    var openRect: CGRect {
        style == .widget && (tab == .files || AlarmService.shared.isRinging) ? geometry.pageRect : geometry.openRect
    }

    /// The parts of the open notch that take clicks. In Widget that's the pills and the widgets, not
    /// the see-through corners beside them.
    var clickRects: [CGRect] {
        guard style == .widget else { return [openRect] }
        let notchHeight = geometry.notchRect.height
        var strip = geometry.closedRect(left: 0, right: 0)
        for pill in [leftPill, rightPill] where !pill.isEmpty { strip = strip.union(pill.insetBy(dx: -Spacing.s, dy: 0)) }
        strip = CGRect(x: strip.minX, y: 0, width: strip.width, height: max(notchHeight, strip.maxY))
        let body = openRect
        return [strip, CGRect(x: body.minX, y: notchHeight, width: body.width, height: body.height - notchHeight)]
    }

    /// Staying inside this keeps the notch open: everything that's shown, and in Widget also the
    /// space between (so moving from a pill to a small widget doesn't close it) and the closed notch
    /// it was opened from.
    var stayOpenRect: CGRect {
        guard style == .widget else { return openRect }
        return clickRects.reduce(hotZone) { $0.union($1) }
    }

    // MARK: Closed wings (SPEC §4.1)

    /// What the right wing shows.
    enum RightWing { case none, bars, time }

    /// A running timer or stopwatch beats the bars.
    var rightWingContent: RightWing {
        if TimerStore.shared.isRunning || StopwatchStore.shared.isRunning { return .time }
        return music.isMusicActive ? .bars : .none
    }

    /// Number of characters of the time in the closed wing ("9:59" → 4); set by the wing itself, so
    /// the wing resizes when the time gets shorter or longer.
    var closedTimeLength = 0

    /// As wide as the notch is tall: the square cover sits the same distance from every side.
    var leftWingWidth: CGFloat { music.isMusicActive ? geometry.closedHeight : 0 }

    /// Fits what it shows, with the same gap on its sides as above and below.
    var rightWingWidth: CGFloat {
        let h = geometry.closedHeight
        switch rightWingContent {
        case .none:
            return 0
        case .bars:
            let bars = WingLayout.bars(height: h, count: SettingsStore.shared.settings.musicBarCount)
            return bars.width + bars.inset * 2
        case .time:
            _ = closedTimeLength   // re-measure when the length changes
            let inset = (h - ClosedTimeView.capHeight) / 2
            return ClosedTimeView.textWidth(ClosedTimeView.text(at: Date()) ?? "0:00") + inset * 2
        }
    }

    var wingsVisible: Bool { leftWingWidth > 0 || rightWingWidth > 0 }
    var closedRect: CGRect { geometry.closedRect(left: leftWingWidth, right: rightWingWidth) }
    var hotZone: CGRect { geometry.hotZone(left: leftWingWidth, right: rightWingWidth) }

    /// Screen brightness only on the built-in display's notch (it would control the wrong display elsewhere).
    var showsScreenBrightness: Bool { isBuiltin && BrightnessService.shared.screenAvailable }
    /// Keyboard brightness on any notch, but only while the lid is open.
    var showsKeyboardBrightness: Bool { builtinScreenPresent && BrightnessService.shared.keyboardAvailable }

    /// Whether the black closed shape is drawn.
    var showsClosedShape: Bool { geometry.hasRealNotch || showFakeNotchWhenIdle }
}
