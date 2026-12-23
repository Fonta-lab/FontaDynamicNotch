import SwiftUI

/// Settings › Appearance (SPEC §10.2): the live preview, then the style and its options.
struct AppearanceSettingsView: View {
    @Bindable private var store = SettingsStore.shared
    private var isWidget: Bool { store.settings.appStyle == .widget }

    var body: some View {
        VStack(spacing: 0) {
            NotchPreview()
            Divider()
            Form {
                Section {
                    Picker("Style", selection: $store.settings.appStyle) {
                        Text("Classic").tag(AppStyle.classic)
                        Text("Widget").tag(AppStyle.widget)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(isWidget ? "Separate Liquid Glass widgets floating under the notch."
                                  : "One panel around the notch, Solid or Liquid Glass.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if isWidget { WidgetSwitchesSection() }
                LookSections(theme: Binding(get: { ThemeStore.shared.current }, set: { ThemeStore.shared.update($0) }),
                             isWidget: isWidget)
            }
        }
    }
}

/// Which widgets show, and in what order.
private struct WidgetSwitchesSection: View {
    @Bindable private var store = SettingsStore.shared

    var body: some View {
        let order = store.settings.widgetOrder
        Section {
            ForEach(Array(order.enumerated()), id: \.element) { i, widget in
                let isOnlyOne = store.settings.visibleWidgets == [widget]
                HStack {
                    Toggle(isOn: Binding(get: { store.settings.visibleWidgets.contains(widget) },
                                         set: { set(widget, $0) })) {
                        Label(widget.title, systemImage: widget.symbol)
                    }
                    .disabled(isOnlyOne)
                    .help(isOnlyOne ? "At least one widget is always on" : "")
                    MoveButtons(name: widget.title, index: i, count: order.count) { store.settings.widgetOrder.swapAt(i, i + $0) }
                }
            }
        } header: {
            Text("Widgets")
        } footer: {
            Text("Drag the widgets in the preview to reorder them, or use the arrows. At least one is always on.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func set(_ widget: NotchWidget, _ on: Bool) {
        store.settings.setWidget(widget, visible: on)
        if widget == .calendar, on { CalendarStore.shared.requestAccess() }   // macOS asks only the first time
    }
}

/// Up and down arrows for a row that can be reordered.
struct MoveButtons: View {
    let name: String
    let index: Int
    let count: Int
    /// −1 = up, 1 = down.
    let move: (Int) -> Void

    var body: some View {
        Button { move(-1) } label: { Image(systemName: "chevron.up") }
            .buttonStyle(.borderless).disabled(index == 0).accessibilityLabel("Move \(name) up")
        Button { move(1) } label: { Image(systemName: "chevron.down") }
            .buttonStyle(.borderless).disabled(index == count - 1).accessibilityLabel("Move \(name) down")
    }
}

/// Everything about how the notch looks. Classic and Widget share these values.
private struct LookSections: View {
    @Binding var theme: Theme
    let isWidget: Bool
    /// The Widget style is always glass.
    private var isGlass: Bool { isWidget || theme.isGlass }

    var body: some View {
        Section {
            if !isWidget {
                Picker("Look", selection: $theme.surfaceStyle) {
                    Text("Solid").tag(SurfaceStyle.solid)
                    Text("Liquid Glass").tag(SurfaceStyle.liquidGlass)
                }
                .pickerStyle(.segmented)
            }
            if isGlass {
                Picker("Glass", selection: $theme.glassVariant) {
                    Text("Regular").tag(GlassVariant.regular)
                    Text("Clear").tag(GlassVariant.clear)
                }
                .pickerStyle(.segmented)
                .disabled(!GlassSupport.isFullGlassAvailable)
                // Same idea as macOS's own Liquid Glass slider: clear on the left, tinted on the right.
                LabeledContent("Transparency") {
                    Slider(value: $theme.glassOpacity, in: 0...1) {
                        Text("Transparency")
                    } minimumValueLabel: {
                        Image(systemName: "rectangle.on.rectangle").help("See-through")
                    } maximumValueLabel: {
                        Image(systemName: "rectangle.fill.on.rectangle.fill").help("Full glass")
                    }
                    .labelsHidden()
                }
            }
        } header: {
            Text(isWidget ? "Glass" : "Look")
        } footer: {
            if isGlass, !GlassSupport.isFullGlassAvailable {
                Label("Real Liquid Glass needs macOS 26. This Mac uses a blurred material instead.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        Section {
            Picker("Tint", selection: $theme.tintMode) {
                Text("Clear").tag(TintMode.clear)
                Text("Solid colour").tag(TintMode.solid)
                Text("Artwork").tag(TintMode.artwork)
            }
            .pickerStyle(.segmented)
            if theme.tintMode == .solid {
                ColorPicker("Tint colour", selection: Binding(get: { theme.glassTintColor.color },
                                                              set: { theme.glassTintColor = CodableColor($0) }),
                            supportsOpacity: false)
            }
            LabeledSlider(title: "Tint intensity",
                          value: Binding(get: { theme.tintIntensity(glass: isGlass) },
                                         set: { theme.setTintIntensity($0, glass: isGlass) }),
                          range: 0...1, format: { "\(Int($0 * 100))%" })
                .disabled(theme.tintMode == .clear)
        } header: {
            Text("Tint")
        } footer: {
            Text(tintNote).font(.caption).foregroundStyle(.secondary)
        }
        Section("Sliders") {
            points("Height", \.sliderHeight, 2...10)
            points("Knob size", \.knobSize, 6...18)
                .disabled(theme.knobShape == .none)
            Picker("Knob shape", selection: $theme.knobShape) {
                Text("Circle").tag(KnobShape.circle)
                Text("Capsule").tag(KnobShape.capsule)
                Text("None").tag(KnobShape.none)
            }
            Toggle("Show knob only on hover", isOn: $theme.knobOnlyOnHover)
                .disabled(theme.knobShape == .none)
            Toggle("Knob shadow", isOn: $theme.knob3D)
                .disabled(theme.knobShape == .none)
            Picker("Fill", selection: $theme.sliderFillStyle) {
                Text("White").tag(SliderFillStyle.solid)
                Text("Artwork colour").tag(SliderFillStyle.artwork)
            }
        }
        if !isWidget {
            Section("Corner rounding") {
                points("Open notch bottom corners", \.openCornerRadius, 0...40)
                points("Open notch top corners", \.topFilletRadius, 0...20)
                points("Closed notch bottom corners", \.closedBottomRadius, 0...16)
                points("Album cover (open)", \.coverRadiusOpen, 0...40)
                points("Album cover (closed)", \.coverRadiusClosed, 0...12)
                points("Buttons", \.buttonRadius, 0...16)
            }
        }
        Section("Shadow") {
            Toggle(isWidget ? "Shadow under the widgets" : "Shadow under the open notch", isOn: $theme.shadowEnabled)
            Group {
                ColorPicker("Colour", selection: Binding(get: { theme.shadowTint.color },
                                                         set: { theme.shadowTint = CodableColor($0) }))
                LabeledSlider(title: "Opacity", value: $theme.shadowOpacity, range: 0...1, format: { "\(Int($0 * 100))%" })
                points("Blur", \.shadowRadius, 0...(isWidget ? 13 : 40))
                points("Vertical offset", \.shadowYOffset, -10...20)
            }
            .disabled(!theme.shadowEnabled)
        }
        Section("Icon size") {
            points("Top bar icons", \.topBarIconSize, 9...18)
            points("Music controls", \.controlIconSize, 11...24)
        }
    }

    private var tintNote: String {
        switch theme.tintMode {
        case .clear: isGlass ? "Plain glass, no colour." : "Always black."
        case .solid: "Very bright colours are darkened a little, so the white text stays readable."
        case .artwork: "Uses the album cover's colour while music is active, and no tint otherwise."
        }
    }

    private func points(_ title: String, _ key: WritableKeyPath<Theme, CGFloat>, _ range: ClosedRange<Double>) -> some View {
        LabeledSlider(title: title, value: $theme[dynamicMember: key].double, range: range, step: 1,
                      format: { "\(Int($0)) pt" })
    }
}
