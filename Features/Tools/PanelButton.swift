import SwiftUI

/// The square-ish buttons at the bottom of the tool panels. Equal width, content centred.
struct PanelButton: View {
    let theme: Theme
    var symbol: String? = nil
    var title: String? = nil
    var enabled = true
    var help: String = ""
    let action: () -> Void
    @Environment(\.notchScale) private var k

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                if let symbol { Image(systemName: symbol).font(.notch(.subheadline, k).weight(.semibold)) }
                if let title { Text(title).font(.notch(.body, k).weight(.bold).monospacedDigit()) }
            }
            .foregroundStyle(theme.primaryText.opacity(enabled ? 1 : 0.35))
            .frame(maxWidth: .infinity, minHeight: 26 * k, maxHeight: 26 * k)
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius, filled: true, padded: false, tint: theme.primaryText))
        .disabled(!enabled)
        .help(help)
        .accessibilityLabel(help.isEmpty ? (title ?? "") : help)
    }
}
