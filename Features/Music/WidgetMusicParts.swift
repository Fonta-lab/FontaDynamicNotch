import SwiftUI

/// Pieces of the iPhone-style music widget, used by the Widget style:
/// a round output-device button and a small volume bar under the song progress.

extension Theme {
    /// The theme's slider with the iPhone player's bar thickness. The knob follows the theme's own
    /// settings (shape, size, "Show knob only on hover"), a little smaller to suit the widget.
    func widgetSlider(height: CGFloat, knob: CGFloat) -> Theme {
        var t = self
        t.sliderHeight = height
        t.knobSize *= knob
        return t
    }
}

/// Round glass button with the current output device (AirPods, speakers…); opens the device list.
struct DeviceCircleButton: View {
    let theme: Theme
    @Binding var showDevices: Bool
    private var audio: AudioService { .shared }

    /// At 100 %.
    static let size: CGFloat = 24
    @Environment(\.notchScale) private var k

    var body: some View {
        Button { showDevices.toggle() } label: {
            Image(systemName: audio.currentDevice?.symbol ?? "hifispeaker")
                .font(.system(size: 11 * k, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(showDevices ? 1 : 0.9))
                .frame(width: Self.size * k, height: Self.size * k)
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(radius: Self.size * k / 2, filled: true, padded: false, tint: theme.primaryText))
        .help(audio.currentDevice?.name ?? "Output")
        .accessibilityLabel("Output device")
        .accessibilityValue(audio.currentDevice?.name ?? "")
    }
}

/// Small volume bar: speaker (click = mute), thin slider, loud speaker.
struct WidgetVolumeRow: View {
    let theme: Theme
    @Environment(\.notchScale) private var k
    private var audio: AudioService { .shared }

    var body: some View {
        let s = audio.state
        HStack(spacing: Spacing.xxs * k) {
            Button { audio.toggleMute() } label: {
                Image(systemName: audio.isEffectivelyMuted ? "speaker.slash.fill" : "speaker.fill")
                    .font(.system(size: 9 * k, weight: .semibold))
                    .foregroundStyle(theme.iconColor.opacity(audio.isEffectivelyMuted ? 0.5 : 0.8))
                    .frame(width: 16 * k, height: 14 * k)
                    .contentShape(Rectangle())
            }
            .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius(height: 14 * k), tint: theme.primaryText))
            .help(audio.isEffectivelyMuted ? "Unmute" : "Mute")
            .accessibilityLabel(audio.isEffectivelyMuted ? "Unmute" : "Mute")

            NotchSlider(value: Double(s.isMuted ? 0 : s.volume), theme: theme.widgetSlider(height: theme.sliderHeight * 0.8, knob: 0.75),
                        label: "Volume", enabled: s.hasVolumeControl,
                        onChange: { audio.setVolume($0) }, onEnd: { audio.setVolume($0) })
                .frame(height: 14 * k)
                .help(s.hasVolumeControl ? "" : "This device has no volume control")

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 9 * k, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(0.8))
                .frame(width: 16 * k, height: 14 * k)
                .accessibilityHidden(true)
        }
    }
}
