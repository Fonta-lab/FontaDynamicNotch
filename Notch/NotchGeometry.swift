import AppKit

/// All the rectangles for one screen's notch.
/// Local rects use SwiftUI coordinates inside the panel: origin at the panel's top-left, y grows downward.
struct NotchGeometry: Equatable {
    /// Room around the open shape for the shadow and the top fillets (M2).
    static let margin: CGFloat = 24
    /// Fallback width for a fake notch when no built-in notch is known. [Guess]
    static let defaultFakeNotchWidth: CGFloat = 185

    var hasRealNotch: Bool
    var notchSize: CGSize
    var panelFrame: CGRect      // global AppKit coordinates
    var notchRect: CGRect       // local
    var openRect: CGRect        // local
    /// Widget style: the Files tab and the alarm, which replace the widgets (they need more room than
    /// one small widget). Same as `openRect` in Classic.
    var pageRect: CGRect        // local
    /// Widget style: size of the widgets (1 = 100 %), already reduced if the screen is too narrow.
    var scale: CGFloat = 1
    /// Same for the top-bar pills, which also can't get taller than the notch.
    var topBarScale: CGFloat = 1
    var wingWidth: CGFloat
    var closedHeight: CGFloat   // notch height + the user's fine-tune

    /// Width of the right wing when it shows a time ("1:23:45" needs more room than the bars). [Guess]
    static let timeWingWidth: CGFloat = 68

    /// The closed black shape: the notch plus a left and a right wing (either can be 0).
    func closedRect(left: CGFloat, right: CGFloat) -> CGRect {
        CGRect(x: notchRect.minX - left, y: 0, width: notchRect.width + left + right, height: closedHeight)
    }

    /// Where hovering opens the notch: the closed shape, a little wider and taller. [Guess]
    func hotZone(left: CGFloat, right: CGFloat) -> CGRect {
        let c = closedRect(left: left, right: right)
        return CGRect(x: c.minX - 8, y: 0, width: c.width + 16, height: c.height + 4)
    }

    func leftWing(_ width: CGFloat) -> CGRect { CGRect(x: notchRect.minX - width, y: 0, width: width, height: closedHeight) }
    func rightWing(_ width: CGFloat) -> CGRect { CGRect(x: notchRect.maxX, y: 0, width: width, height: closedHeight) }

    static func compute(screen: NSScreen, settings: AppSettings, knownNotchWidth: CGFloat?) -> NotchGeometry {
        let frame = screen.frame
        let safeTop = screen.safeAreaInsets.top
        let real: Bool
        var notchW: CGFloat
        let notchH: CGFloat
        var centerX = frame.midX

        if safeTop > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            real = true
            notchW = frame.width - left.width - right.width
            notchH = safeTop
            centerX = frame.minX + left.width + notchW / 2
        } else {
            real = false
            notchW = knownNotchWidth ?? defaultFakeNotchWidth
            let menuBar = frame.maxY - screen.visibleFrame.maxY
            notchH = menuBar > 0 ? menuBar : NSStatusBar.system.thickness
        }
        notchW = max(notchW, 60)

        let openW: CGFloat, openH: CGFloat, pageW: CGFloat, panelW: CGFloat
        var scale: CGFloat = 1, topBarScale: CGFloat = 1
        switch settings.appStyle {
        case .classic:
            // The calendar block adds its own room, so nothing else gets narrower.
            let calendar = settings.classicCalendar ? WidgetMetrics.classicCalendarWidth + Spacing.m : 0
            let room = 2 * min(centerX - frame.minX, frame.maxX - centerX)
            openW = min(max(CGFloat(settings.classicWidth), notchW + 120) + calendar, room)
            openH = max(CGFloat(settings.openHeight), notchH + 60)
            pageW = openW
            panelW = openW + margin * 2
        case .widget:
            let row = WidgetMetrics.rowWidth(settings.visibleWidgets) + WidgetMetrics.sideMargin * 2
            let page = max(row, WidgetMetrics.minimumPageWidth + WidgetMetrics.sideMargin * 2)
            let room = 2 * min(centerX - frame.minX, frame.maxX - centerX)
            let range = WidgetMetrics.scaleRange
            let wanted = CGFloat(min(range.upperBound, max(range.lowerBound, settings.widgetScale)))
            scale = min(wanted, room / page)
            topBarScale = min(scale, max(min(scale, 1), notchH / TopBarMetrics.pillHeight))
            openW = row * scale
            pageW = page * scale
            openH = notchH + (WidgetMetrics.height + WidgetMetrics.verticalMargin * 2) * scale
            // Room for the widgets and for the pills beside the notch with a slider expanded.
            let pills = notchW + 2 * (WidgetMetrics.verticalMargin + TopBarMetrics.widestPill * topBarScale)
            panelW = (max(pageW, pills) / 2).rounded(.up) * 2 + margin * 2
        }
        let panelH = openH + margin * 1.75   // room for the soft shadow underneath
        let panelFrame = CGRect(x: (centerX - panelW / 2).rounded(), y: frame.maxY - panelH, width: panelW, height: panelH)

        let notchRect = CGRect(x: (panelW - notchW) / 2, y: 0, width: notchW, height: notchH)
        let openRect = CGRect(x: (panelW - openW) / 2, y: 0, width: openW, height: openH)
        let pageRect = CGRect(x: (panelW - pageW) / 2, y: 0, width: pageW, height: openH)
        let wing = min(CGFloat(settings.closedWingWidth), (openW - notchW) / 2)

        return NotchGeometry(hasRealNotch: real, notchSize: CGSize(width: notchW, height: notchH),
                             panelFrame: panelFrame, notchRect: notchRect, openRect: openRect, pageRect: pageRect,
                             scale: scale, topBarScale: topBarScale, wingWidth: wing,
                             closedHeight: max(notchH, notchH + CGFloat(settings.closedHeightExtra)))
    }

    /// The same geometry with local rects shifted so the open rect starts at x = 0
    /// (for views laid out inside the open area).
    var relativeToOpenRect: NotchGeometry {
        var g = self
        g.notchRect.origin.x -= openRect.minX
        g.openRect.origin.x = 0
        return g
    }

    /// Converts a local rect to global AppKit coordinates.
    func toGlobal(_ r: CGRect) -> CGRect {
        CGRect(x: panelFrame.minX + r.minX, y: panelFrame.maxY - r.maxY, width: r.width, height: r.height)
    }
}
