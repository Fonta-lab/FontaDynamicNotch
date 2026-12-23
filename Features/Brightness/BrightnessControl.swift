import SwiftUI

/// Top-bar brightness button. Hovering expands it sideways into a slider capsule (the neighbours
/// slide aside); leaving collapses it, unless a drag is still going on.
struct BrightnessControl: View {
    /// In a floating pill the control sits against the notch, so its slider opens on the left of the
    /// icon (away from the notch) and the icon stays under the mouse.
    @Environment(\.notchFloating) private var floating
    @Environment(\.notchScale) private var k
    let kind: BrightnessService.Kind
    let theme: Theme
    let spring: Animation
    /// Same in Classic when there's no room for the slider before the notch.
    var opensLeft = false
    private var left: Bool { floating || opensLeft }
    private var service: BrightnessService { .shared }

    /// At 100 %: the icon with its padding, and what an open slider adds.
    static let width: CGFloat = 20 + Spacing.xs * 2
    static let expansion: CGFloat = 64 + Spacing.xs + (Spacing.s - Spacing.xs)

    @State private var hovering = false
    @State private var dragging = false

    var body: some View {
        let expanded = hovering || dragging
        HStack(spacing: Spacing.xs * k) {
            if expanded && left { slider }
            Image(systemName: symbol)
                .font(.system(size: theme.topBarIconSize, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(0.9))
                .frame(width: 20 * k)
            if expanded && !left { slider }
        }
        .padding(.leading, (expanded && left ? Spacing.s : Spacing.xs) * k)
        .padding(.trailing, (expanded && !left ? Spacing.s : Spacing.xs) * k)
        .frame(height: TopBarMetrics.itemHeight * k)
        // On glass the pill around it is the background already; a fill on top showed as a white haze.
        .background(Capsule().fill(theme.primaryText.opacity(expanded && !floating ? Highlight.hover : 0)))
        .contentShape(Capsule())
        .notchHover { inside in
            hovering = inside
            if inside { service.refresh(kind) }   // follow changes made with the keyboard keys
        }
        .animation(spring, value: expanded)
        .help(title)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var slider: some View {
        NotchSlider(value: service.level(kind), theme: theme, label: title,
                    onChange: { service.set(kind, $0) },
                    onEnd: { service.set(kind, $0) },
                    onEditingChanged: { dragging = $0 })
            .frame(width: 64 * k)
            .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: left ? .trailing : .leading)))
    }

    private var title: String { kind == .screen ? "Screen brightness" : "Keyboard brightness" }

    private var symbol: String {
        let v = service.level(kind)
        switch kind {
        case .screen: return v < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .keyboard: return v < 0.01 ? "light.min" : "light.max"
        }
    }
}
