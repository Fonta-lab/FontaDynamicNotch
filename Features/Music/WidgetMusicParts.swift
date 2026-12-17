import SwiftUI

/// Pieces of the iPhone-style music widget, used with "Control Center style" glass:
/// a round output-device button and a small volume bar under the song progress.

extension Theme {
    /// The theme's slider with the iPhone player's bar thickness. The knob follows the theme's own
    /// settings (shape, size, "Show knob only on hover").
    func widgetSlider(height: CGFloat) -> Theme {
        var t = self
        t.sliderHeight = height
        return t
    }
}

/// Round glass button with the current output device (AirPods, speakers…); opens the device list.
struct DeviceCircleButton: View {
    let theme: Theme
    @Binding var showDevices: Bool
    private var audio: AudioService { .shared }

    static let size: CGFloat = 28

    var body: some View {
        Button { showDevices.toggle() } label: {
            Image(systemName: audio.currentDevice?.symbol ?? "hifispeaker")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(showDevices ? 1 : 0.9))
                .frame(width: Self.size, height: Self.size)
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(radius: Self.size / 2, filled: true, padded: false, tint: theme.primaryText))
        .help(audio.currentDevice?.name ?? "Output")
        .accessibilityLabel("Output device")
        .accessibilityValue(audio.currentDevice?.name ?? "")
    }
}

/// Small volume bar: speaker (click = mute), thin slider, loud speaker.
struct WidgetVolumeRow: View {
    let theme: Theme
    private var audio: AudioService { .shared }

    var body: some View {
        let s = audio.state
        HStack(spacing: Spacing.xs) {
            Button { audio.toggleMute() } label: {
                Image(systemName: audio.isEffectivelyMuted ? "speaker.slash.fill" : "speaker.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.iconColor.opacity(audio.isEffectivelyMuted ? 0.5 : 0.8))
                    .frame(width: 22, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius(height: 20), tint: theme.primaryText))
            .help(audio.isEffectivelyMuted ? "Unmute" : "Mute")
            .accessibilityLabel(audio.isEffectivelyMuted ? "Unmute" : "Mute")

            NotchSlider(value: Double(s.isMuted ? 0 : s.volume), theme: theme.widgetSlider(height: 5),
                        label: "Volume", enabled: s.hasVolumeControl,
                        onChange: { audio.setVolume($0) }, onEnd: { audio.setVolume($0) })
                .help(s.hasVolumeControl ? "" : "This device has no volume control")

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(0.8))
                .frame(width: 22, height: 20)
                .accessibilityHidden(true)
        }
    }
}
