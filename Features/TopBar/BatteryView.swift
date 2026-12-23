import SwiftUI

/// Battery percentage and icon in the top bar.
struct BatteryView: View {
    let theme: Theme
    private var battery: BatteryService { .shared }
    @Environment(\.notchScale) private var k

    var body: some View {
        let size = theme.topBarIconSize
        HStack(spacing: Spacing.xs * k) {
            Text("\(battery.percent)%")
                .font(.system(size: size * 0.8, weight: .semibold).monospacedDigit())
                .foregroundStyle(theme.primaryText)
            HStack(spacing: size * 0.08) {
                let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                shape.strokeBorder(theme.iconColor.opacity(0.6), lineWidth: 1)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: size * 0.13, style: .continuous)
                            .fill(level)
                            .frame(width: max(size * 0.14, (size * 1.6 - 4) * CGFloat(battery.percent) / 100))
                            .padding(2)
                    }
                    .overlay {
                        if battery.isPluggedIn {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: size * 0.55, weight: .bold))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.7), radius: 1)
                        }
                    }
                    .frame(width: size * 1.6, height: size * 0.78)
                Capsule().fill(theme.iconColor.opacity(0.6)).frame(width: 1.5, height: size * 0.28)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, Spacing.xs * k)
        .frame(height: TopBarMetrics.itemHeight * k)
        .help(battery.isPluggedIn ? "Battery \(battery.percent)%, connected to power" : "Battery \(battery.percent)%")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery")
        .accessibilityValue("\(battery.percent) percent" + (battery.isPluggedIn ? ", connected to power" : ""))
    }

    private var level: Color {
        if battery.isPluggedIn { return .green }
        return battery.percent <= 20 ? .red : theme.iconColor
    }
}

/// Opens the Settings window.
struct OpenSettingsButton: View {
    let theme: Theme
    @Environment(\.notchScale) private var k

    var body: some View {
        Button { SettingsWindowController.shared.show() } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: theme.topBarIconSize, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(0.9))
                .frame(width: 28 * k, height: TopBarMetrics.itemHeight * k)
        }
        .buttonStyle(NotchButtonStyle(radius: TopBarMetrics.itemHeight * k / 2, tint: theme.primaryText))
        .help("Open Settings")
        .accessibilityLabel("Open Settings")
    }
}
