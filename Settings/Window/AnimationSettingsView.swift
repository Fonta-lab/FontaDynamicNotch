import SwiftUI

/// Animations (SPEC §9): the open and close springs (duration, bounce), each with a reset.
/// The other springs (wings, brightness, tab switch, alarm) keep their saved values, without settings.
struct AnimationSettingsView: View {
    @Bindable private var store = SettingsStore.shared

    private let rows: [(String, WritableKeyPath<AnimationSettings, SpringSetting>)] = [
        ("Open", \.open),
        ("Close", \.close),
    ]

    var body: some View {
        Form {
            ForEach(rows, id: \.0) { title, key in
                Section(title) {
                    SpringEditor(spring: Binding(get: { store.settings.animations[keyPath: key] },
                                                 set: { store.settings.animations[keyPath: key] = $0 }),
                                 defaultValue: AnimationSettings()[keyPath: key])
                }
            }
        }
    }
}

struct SpringEditor: View {
    @Binding var spring: SpringSetting
    let defaultValue: SpringSetting

    var body: some View {
        LabeledSlider(title: "Duration", value: simple(\.duration), range: 0.05...1.5, format: { String(format: "%.2f s", $0) })
        LabeledSlider(title: "Bounce", value: simple(\.bounce), range: -0.5...0.9)
        HStack {
            Spacer()
            Button("Reset to default") { spring = defaultValue }
                .disabled(spring == defaultValue)
        }
    }

    /// Simple-mode values, converted to and from the stored response / damping.
    private func simple(_ key: KeyPath<Spring, TimeInterval>) -> Binding<Double> {
        Binding(
            get: { Spring(response: spring.response, dampingRatio: spring.dampingFraction)[keyPath: key] },
            set: { newValue in
                let current = Spring(response: spring.response, dampingRatio: spring.dampingFraction)
                let duration = key == \Spring.duration ? newValue : current.duration
                let bounce = key == \Spring.bounce ? newValue : current.bounce
                let s = Spring(duration: max(0.05, duration), bounce: bounce)
                spring.response = s.response
                spring.dampingFraction = s.dampingRatio
            })
    }
}
