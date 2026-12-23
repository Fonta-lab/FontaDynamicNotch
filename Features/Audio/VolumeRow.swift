import SwiftUI

/// Speaker (click = mute), system volume slider, output-device button (SPEC §5.2, §6).
struct VolumeRow: View {
    let theme: Theme
    @Binding var showDevices: Bool
    private var audio: AudioService { .shared }

    var body: some View {
        let s = audio.state
        HStack(spacing: Spacing.s) {
            Button { audio.toggleMute() } label: {
                Image(systemName: speakerSymbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.iconColor.opacity(audio.isEffectivelyMuted ? 0.5 : 0.9))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius(height: 24), tint: theme.primaryText))
            .padding(.vertical, -3)   // 24 pt click area in the 18 pt row
            .help(audio.isEffectivelyMuted ? "Unmute" : "Mute")
            .accessibilityLabel(audio.isEffectivelyMuted ? "Unmute" : "Mute")

            NotchSlider(value: Double(s.isMuted ? 0 : s.volume), theme: theme, label: "Volume", enabled: s.hasVolumeControl,
                        onChange: { audio.setVolume($0) }, onEnd: { audio.setVolume($0) })
                .help(s.hasVolumeControl ? "" : "This device has no volume control")

            Button { showDevices.toggle() } label: {
                Image(systemName: audio.currentDevice?.symbol ?? "hifispeaker")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.iconColor.opacity(showDevices ? 1 : 0.8))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius(height: 24), tint: theme.primaryText))
            .padding(.vertical, -3)
            .help(audio.currentDevice?.name ?? "Output")
            .accessibilityLabel("Output device")
            .accessibilityValue(audio.currentDevice?.name ?? "")
        }
    }

    private var speakerSymbol: String {
        if audio.isEffectivelyMuted { return "speaker.slash.fill" }
        let v = audio.state.volume
        return v < 0.34 ? "speaker.wave.1.fill" : v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }
}

/// Inline list of output devices, shown under the volume row. The notch stays open while it's shown.
struct OutputDeviceList: View {
    let theme: Theme
    let onPick: () -> Void
    /// Called on any click outside the list (closes it).
    var onClickOutside: (() -> Void)? = nil
    private var audio: AudioService { .shared }
    @Environment(\.notchGlassControls) private var glass
    @Environment(\.notchScale) private var k
    @State private var clickMonitors: [Any] = []

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(audio.state.devices) { device in
                    Button {
                        audio.selectDevice(device.id)
                        onPick()
                    } label: {
                        HStack(spacing: Spacing.s) {
                            Image(systemName: device.symbol).frame(width: 16)
                            Text(device.name).lineLimit(1).truncationMode(.tail)
                            Spacer(minLength: Spacing.xs)
                            if device.id == audio.state.defaultDeviceID {
                                Image(systemName: "checkmark").font(.notch(.caption1, k).weight(.bold))
                            }
                        }
                        .font(.notch(.subheadline, k).weight(.medium))
                        .foregroundStyle(theme.primaryText)
                        .padding(.horizontal, Spacing.s)
                        .frame(height: 24 * k)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius(height: 24 * k), tint: theme.primaryText))
                    .accessibilityAddTraits(device.id == audio.state.defaultDeviceID ? .isSelected : [])
                }
            }
            .padding(Spacing.xs)
        }
        .frame(maxHeight: 88 * k)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            // Rows sit Spacing.xs in, so the list's corner is the rows' corner plus that gap.
            let shape = RoundedRectangle(cornerRadius: theme.buttonRadius(height: 24 * k) + Spacing.xs, style: .continuous)
            if glass {
                NotchPanelBackground(shape: shape, tint: theme.primaryText, strength: 0)
            } else {
                shape.fill(Color.black.opacity(0.88))
                    .overlay(shape.stroke(theme.primaryText.opacity(Highlight.hover), lineWidth: 1))
            }
        }
        .shadow(color: .black.opacity(glass ? 0.25 : 0.4), radius: 8, y: 3)
        .onAppear { startClickMonitor() }
        .onDisappear { stopClickMonitor() }
    }

    /// Any click closes the list: one on a row picks first (the close runs after the click is handled),
    /// one on the device button just toggles it shut. Only installed while the list is shown.
    private func startClickMonitor() {
        guard let onClickOutside, clickMonitors.isEmpty else { return }
        let close = { DispatchQueue.main.async { onClickOutside() } }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { event in
            close()
            return event
        }) { clickMonitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { _ in close() }) {
            clickMonitors.append(global)
        }
    }

    private func stopClickMonitor() {
        clickMonitors.forEach(NSEvent.removeMonitor)
        clickMonitors = []
    }
}
