import SwiftUI

/// The overall style of the notch (v0.7). It sits above the theme's surface: Classic is one panel
/// (Solid or Liquid Glass), Widget is always separate floating Liquid Glass widgets.
enum AppStyle: String, Codable, CaseIterable, Sendable { case classic, widget }

/// The widgets of the Widget style, in their default order.
enum NotchWidget: String, Codable, CaseIterable, Identifiable, Sendable {
    case media, timer, calendar
    var id: String { rawValue }

    var title: String {
        switch self {
        case .media: "Media player"
        case .timer: "Timer and stopwatch"
        case .calendar: "Calendar"
        }
    }

    var symbol: String {
        switch self {
        case .media: "music.note"
        case .timer: "timer"
        case .calendar: "calendar"
        }
    }
}

/// Sizes of the Widget style at 100 %, in points. Everything is multiplied by one scale, so the
/// proportions never change.
enum WidgetMetrics {
    static let height: CGFloat = 144
    /// Between widgets.
    static let gap: CGFloat = 12
    /// Left and right of the row.
    static let sideMargin: CGFloat = 16
    /// Between the top bar and the widgets, and under the widgets.
    static let verticalMargin: CGFloat = 8
    static let cornerRadius: CGFloat = 26
    /// The cover's distance from the widget's left, top and bottom edges. The cover's corner is the
    /// widget's corner minus this, so the two curves are concentric.
    static let coverInset: CGFloat = 13
    static let coverSide: CGFloat = height - coverInset * 2
    static let coverRadius: CGFloat = cornerRadius - coverInset
    static let scaleRange: ClosedRange<Double> = 0.85...1.25
    /// The Files tab and the alarm replace the row; they need at least the room of these two.
    static let minimumPageWidth = rowWidth([.media, .timer])

    static func width(_ widget: NotchWidget) -> CGFloat {
        switch widget {
        case .media, .calendar: 302
        case .timer: 155
        }
    }

    /// Classic's timer/stopwatch panel.
    static let classicToolWidth: CGFloat = 172
    /// Classic's open width that leaves the player exactly as wide as the media widget.
    static let classicWidth: CGFloat = width(.media) + Spacing.m + classicToolWidth + Spacing.l * 2
    /// The optional calendar block of the Classic style.
    static let classicCalendarWidth: CGFloat = 240

    /// Where each widget starts in the row (at 100 %), in this order.
    static func slots(_ widgets: [NotchWidget]) -> [NotchWidget: CGFloat] {
        var x: CGFloat = 0
        var result: [NotchWidget: CGFloat] = [:]
        for w in widgets { result[w] = x; x += width(w) + gap }
        return result
    }

    static func rowWidth(_ widgets: [NotchWidget]) -> CGFloat {
        widgets.map(width).reduce(0, +) + gap * CGFloat(max(0, widgets.count - 1))
    }
}

extension Theme {
    /// The theme as the chosen style draws it. The style decides the surface and whether widgets
    /// float; what the theme file says about those is kept but not used.
    func styled(_ style: AppStyle) -> Theme {
        var t = withFixedValues()
        let widget = style == .widget
        if widget { t.surfaceStyle = .liquidGlass }
        t.glassButtons = widget
        t.floatingWidgets = widget
        return t
    }

    /// Sizes for the inside of the widgets: scaled, with the corners all widgets share.
    func forWidgets(scale k: CGFloat) -> Theme {
        var t = self
        t.buttonRadius = WidgetMetrics.cornerRadius * k - Spacing.s   // makes panelRadius the widget corner
        t.coverRadiusOpen = WidgetMetrics.coverRadius * k
        t.controlIconSize *= k
        t.sliderHeight *= k
        t.knobSize *= k
        return t
    }

    /// Whether this theme shows floating widgets in v0.6 on this Mac (used once, to pick the style).
    var showedFloatingWidgetsInV06: Bool {
        isGlass && glassButtons && floatingWidgets && GlassSupport.isFullGlassAvailable
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }
}
