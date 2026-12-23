import SwiftUI

/// Settings › Notch (SPEC §10.3): the buttons beside the open notch, the bars beside the closed one, sizes.
struct NotchSettingsView: View {
    @Bindable private var store = SettingsStore.shared

    var body: some View {
        let hasBattery = BatteryService.shared.isPresent
        Form {
            Section {
                moduleRows(\.leftModules)
            } header: {
                Text("Left of the notch")
            } footer: {
                Text("Drag to reorder, or use the arrows. Brightness buttons also hide on their own when they can't work (external screen, lid closed).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                moduleRows(\.rightModules, except: hasBattery ? [] : [.battery])
            } header: {
                Text("Right of the notch")
            } footer: {
                if !hasBattery {
                    Text("This Mac has no battery, so there's no battery item.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Bars beside the closed notch") {
                Stepper(value: $store.settings.musicBarCount, in: 3...8) {
                    LabeledContent("Number of bars", value: "\(store.settings.musicBarCount)")
                }
                LabeledSlider(title: "Speed", value: $store.settings.musicBarSpeed, range: 0.3...2.5,
                              format: { String(format: "%.1f×", $0) })
                Picker("Colour", selection: $store.settings.musicBarsUseArtworkColor) {
                    Text("From the album cover").tag(true)
                    Text("White").tag(false)
                }
            }
            Section("Size") {
                if store.settings.appStyle == .widget {
                    LabeledSlider(title: "Widget size", value: $store.settings.widgetScale, range: WidgetMetrics.scaleRange,
                                  step: 0.05, format: { "\(Int(($0 * 100).rounded()))%" })
                } else {
                    LabeledSlider(title: "Open width", value: $store.settings.classicWidth, range: 480...820, step: 2,
                                  format: { "\(Int($0)) pt" })
                    LabeledSlider(title: "Open height", value: $store.settings.openHeight, range: 150...280, step: 2,
                                  format: { "\(Int($0)) pt" })
                }
            }
        }
    }

    private func moduleRows(_ group: WritableKeyPath<AppSettings, [TopModule]>, except: [TopModule] = []) -> some View {
        let list = store.settings[keyPath: group]
        return ForEach(list.filter { !except.contains($0) }) { module in
            let i = list.firstIndex(of: module) ?? 0
            HStack {
                Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                Image(systemName: module.symbol).frame(width: 20)
                Toggle(module.title, isOn: Binding(
                    get: { store.settings.isVisible(module) },
                    set: { on in
                        store.settings.hiddenModules.removeAll { $0 == module }
                        if !on { store.settings.hiddenModules.append(module) }
                    }))
                if except.isEmpty {
                    MoveButtons(name: module.title, index: i, count: list.count) { move(group, i, $0) }
                }
            }
        }
        .onMove { from, to in
            guard except.isEmpty else { return }
            store.settings[keyPath: group].move(fromOffsets: from, toOffset: to)
        }
    }

    private func move(_ group: WritableKeyPath<AppSettings, [TopModule]>, _ i: Int, _ d: Int) {
        let j = i + d
        guard store.settings[keyPath: group].indices.contains(j) else { return }
        store.settings[keyPath: group].swapAt(i, j)
    }
}
