import SwiftUI

/// Top-bar brightness button. Hovering expands it sideways into a slider capsule (the neighbours
/// slide aside); leaving collapses it, unless a drag is still going on.
struct BrightnessControl: View {
    @Environment(\.notchGlassControls) private var glass
    let kind: BrightnessService.Kind
    let theme: Theme
    let spring: Animation
    private var service: BrightnessService { .shared }

    @State private var hovering = false
    @State private var dragging = false

    var body: some View {
        let expanded = hovering || dragging
        HStack(spacing: Spacing.xs) {
            Image(systemName: symbol)
                .font(.system(size: theme.topBarIconSize, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(0.9))
                .frame(width: 20)
            if expanded {
                NotchSlider(value: service.level(kind), theme: theme, label: title,
                            onChange: { service.set(kind, $0) },
                            onEnd: { service.set(kind, $0) },
                            onEditingChanged: { dragging = $0 })
                    .frame(width: 64)
                    .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .leading)))
            }
        }
        .padding(.leading, Spacing.xs)
        .padding(.trailing, expanded ? Spacing.s : Spacing.xs)
        .frame(height: TopBarMetrics.itemHeight)
        // On glass the pill around it is the background already; a fill on top showed as a white haze.
        .background(Capsule().fill(theme.primaryText.opacity(expanded && !glass ? Highlight.hover : 0)))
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

    private var title: String { kind == .screen ? "Screen brightness" : "Keyboard brightness" }

    private var symbol: String {
        let v = service.level(kind)
        switch kind {
        case .screen: return v < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .keyboard: return v < 0.01 ? "light.min" : "light.max"
        }
    }
}
