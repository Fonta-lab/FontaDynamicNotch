import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case appearance = "Appearance"
    case notch = "Notch"
    case animations = "Animations"
    case media = "Media Player"
    case timers = "Timers"
    case calendar = "Calendar"
    case advanced = "Advanced"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintpalette"
        case .notch: "rectangle.topthird.inset.filled"
        case .animations: "wand.and.stars"
        case .media: "music.note"
        case .calendar: "calendar"
        case .timers: "timer"
        case .advanced: "wrench.and.screwdriver"
        }
    }
}

struct SettingsView: View {
    /// The page shown last, so reopening the window goes back to it.
    private static var last = SettingsSection.general
    @State private var section: SettingsSection? = SettingsView.last

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $section) { s in
                Label(s.rawValue, systemImage: s.symbol).tag(s)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        } detail: {
            Group {
                switch section ?? .general {
                case .general: GeneralSettingsView()
                case .appearance: AppearanceSettingsView()
                case .notch: NotchSettingsView()
                case .animations: AnimationSettingsView()
                case .media: MediaPlayerSettingsView()
                case .calendar: CalendarSettingsView()
                case .timers: TimerSettingsView()
                case .advanced: AdvancedSettingsView()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(section?.rawValue ?? "")
        }
        .onChange(of: section) { _, s in if let s { Self.last = s } }
    }
}

/// A slider row with a value label.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var format: (Double) -> String = { String(format: "%.2f", $0) }

    var body: some View {
        LabeledContent(title) {
            HStack {
                if let step {
                    Slider(value: $value, in: range, step: step)
                } else {
                    Slider(value: $value, in: range)
                }
                Text(format(value)).monospacedDigit().frame(width: 64, alignment: .trailing).foregroundStyle(.secondary)
            }
        }
    }
}

extension Binding where Value == CGFloat {
    /// Lets CGFloat theme values use Double sliders.
    var double: Binding<Double> {
        Binding<Double>(get: { Double(wrappedValue) }, set: { wrappedValue = CGFloat($0) })
    }
}
