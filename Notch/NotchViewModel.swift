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
    /// The selected theme; changes apply live.
    var theme: Theme { ThemeStore.shared.current }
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

    init(geometry: NotchGeometry, screenName: String, isBuiltin: Bool, settings: AppSettings) {
        self.geometry = geometry
        self.screenName = screenName
        self.isBuiltin = isBuiltin
        self.showFakeNotchWhenIdle = settings.showFakeNotchWhenIdle
        self.showDebugOverlay = settings.showDebugOverlay
    }

    // MARK: Closed wings (SPEC §4.1)

    /// What the right wing shows.
    enum RightWing { case none, bars, time }

    /// A running timer or stopwatch beats the bars.
    var rightWingContent: RightWing {
        if TimerStore.shared.isRunning || StopwatchStore.shared.isRunning { return .time }
        return SpotifyService.shared.isMusicActive ? .bars : .none
    }

    /// Number of characters of the time in the closed wing ("9:59" → 4); set by the wing itself, so
    /// the wing resizes when the time gets shorter or longer.
    var closedTimeLength = 0

    /// As wide as the notch is tall: the square cover sits the same distance from every side.
    var leftWingWidth: CGFloat { SpotifyService.shared.isMusicActive ? geometry.closedHeight : 0 }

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
