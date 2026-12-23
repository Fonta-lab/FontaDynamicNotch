import SwiftUI

/// The music part of the Home tab. Classic: cover on the left; volume row directly under the notch,
/// then title, artist, progress and controls. Widget: laid out like the iPhone's player.
/// Either shows a message when there's nothing to play.
struct MediaPanelView: View {
    let theme: Theme
    let settings: AppSettings
    /// Shared with the closed wing's cover, so the cover grows out of the wing when the notch opens.
    let coverNamespace: Namespace.ID
    /// Place in the widgets' pop-in.
    var popOrder = 1
    @Environment(\.notchMusic) private var previewMusic
    private var music: any MusicPlaying { previewMusic ?? MusicHub.shared.current }

    @Environment(\.notchActions) private var actions
    @Environment(\.notchFloating) private var widgetStyle
    @Environment(\.notchScale) private var k
    @State private var showDevices = false

    private static let classicSide: CGFloat = 112

    var body: some View {
        Group {
            if widgetStyle { widgetLayout } else { classicLayout }
        }
        .onChange(of: showDevices) { _, open in actions.setCloseBlocker(.outputList, open) }
        .onChange(of: actions.dismissToken) { showDevices = false }
        .onDisappear { actions.setCloseBlocker(.outputList, false) }
        // Only while open and playing (this view only exists while open): read everything on opening
        // and every 5 s, and check the position every second.
        .task(id: music.isPlaying) {
            guard music.isPlaying else { return }
            music.refresh()
            var seconds = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { break }
                seconds += 1
                if seconds % 5 == 0 { music.refresh() } else { music.checkPosition() }
            }
        }
    }

    private var classicLayout: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            OpenCover(radius: theme.coverRadiusOpen, side: Self.classicSide, namespace: coverNamespace)
            VStack(alignment: .leading, spacing: 0) {
                VolumeRow(theme: theme, showDevices: $showDevices)
                    .frame(height: 18)
                Spacer(minLength: 2)
                mainContent
            }
            .frame(height: Self.classicSide)
            .overlay(alignment: .top) { deviceList(top: 22, width: nil) }
            .animation(Motion.change, value: showDevices)
        }
    }

    /// Fixed proportions (WidgetMetrics): the cover is the same distance from the left, top and
    /// bottom edges; the rest is a column of about 146 pt at 100 %.
    private var widgetLayout: some View {
        HStack(alignment: .top, spacing: Spacing.m * k) {
            OpenCover(radius: theme.coverRadiusOpen, side: WidgetMetrics.coverSide * k, namespace: coverNamespace)
            VStack(alignment: .leading, spacing: Spacing.xs * k) {
                mainContent
                WidgetVolumeRow(theme: theme)
            }
            .overlay(alignment: .topTrailing) {
                DeviceCircleButton(theme: theme, showDevices: $showDevices)
            }
            .frame(height: WidgetMetrics.coverSide * k)
            .popIn(popOrder)   // the cover is left out so it can grow from the small one
            .overlay(alignment: .topTrailing) {
                // Wider than the column, so device names fit.
                deviceList(top: (DeviceCircleButton.size + Spacing.xs) * k, width: 190 * k)
            }
            .animation(Motion.change, value: showDevices)
        }
        .padding(WidgetMetrics.coverInset * k)
    }

    @ViewBuilder private func deviceList(top: CGFloat, width: CGFloat?) -> some View {
        if showDevices {
            ZStack(alignment: .topTrailing) {
                // Clicking anywhere else in this column closes the list.
                Color.black.opacity(0.001)
                    .contentShape(Rectangle())
                    .onTapGesture { showDevices = false }
                OutputDeviceList(theme: theme, onPick: { showDevices = false },
                                 onClickOutside: { showDevices = false })
                    .frame(width: width)
            }
            .padding(.top, top)
            .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
        }
    }

    @ViewBuilder private var mainContent: some View {
        if let notice = music.notice {
            message(notice.text, button: notice.button) { music.resolveNotice() }
        } else if let track = music.track {
            nowPlaying(track)
        } else {
            message("Nothing playing", button: nil) {}
        }
    }

    @ViewBuilder private func nowPlaying(_ track: MusicTrack) -> some View {
        if widgetStyle { widgetNowPlaying(track) } else { classicNowPlaying(track) }
    }

    /// iPhone player layout (the volume bar and device button are added around it).
    private func widgetNowPlaying(_ track: MusicTrack) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                MarqueeText(text: track.name.isEmpty ? "Unknown" : track.name,
                            font: .notch(.body, k).weight(.semibold), color: theme.primaryText)
                MarqueeText(text: track.artist, font: .notch(.subheadline, k), color: theme.secondaryText)
            }
            .padding(.top, -2 * k)
            .padding(.trailing, (DeviceCircleButton.size + Spacing.s) * k)   // room for the device button
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                // Sizes follow Settings › Appearance › Icon size › Music controls, in a smaller range
                // so the largest still fits. Previous, play and next get more room than the others.
                let c = (16 + (theme.controlIconSize / k - 16) * 0.5) * k
                control("shuffle", "Shuffle", active: music.shuffling, enabled: music.can(.shuffle), size: c * 0.66, width: 22 * k) { music.toggleShuffle() }
                control("backward.fill", "Previous track", enabled: music.can(.previous), size: c) { music.previousTrack() }
                control(music.isPlaying ? "pause.fill" : "play.fill", music.isPlaying ? "Pause" : "Play",
                        enabled: music.can(.playPause), size: c * 1.35) { music.playPause() }
                control("forward.fill", "Next track", enabled: music.can(.next), size: c) { music.nextTrack() }
                control("repeat", "Repeat", active: music.repeating, enabled: music.can(.repeats), size: c * 0.66, width: 22 * k) { music.toggleRepeat() }
            }
            .frame(height: 26 * k)
            Spacer(minLength: 0)
            ProgressBar(theme: theme, widgetStyle: true)
        }
    }

    private func classicNowPlaying(_ track: MusicTrack) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MarqueeText(text: track.name.isEmpty ? "Unknown" : track.name,
                        font: .body.weight(.semibold), color: theme.primaryText)
            MarqueeText(text: track.artist, font: .callout, color: theme.secondaryText)
            Spacer(minLength: 4)
            ProgressBar(theme: theme)
            Spacer(minLength: 2)
            controls
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            control("shuffle", "Shuffle", active: music.shuffling, enabled: music.can(.shuffle)) { music.toggleShuffle() }
            control("backward.fill", "Previous track", enabled: music.can(.previous)) { music.previousTrack() }
            control(music.isPlaying ? "pause.fill" : "play.fill", music.isPlaying ? "Pause" : "Play",
                    enabled: music.can(.playPause), size: theme.controlIconSize + 4) { music.playPause() }
            control("forward.fill", "Next track", enabled: music.can(.next)) { music.nextTrack() }
            control("repeat", "Repeat", active: music.repeating, enabled: music.can(.repeats)) { music.toggleRepeat() }
        }
    }

    private func control(_ symbol: String, _ label: String, active: Bool? = nil, enabled: Bool = true, size: CGFloat? = nil, width: CGFloat? = nil,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size ?? theme.controlIconSize, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(!enabled ? 0.25 : active == false ? 0.5 : 1))
                .frame(maxWidth: width ?? .infinity, minHeight: 22 * k)
                // Shuffle / Repeat "on" is shown by a dot too, not only by brightness.
                .overlay(alignment: .bottom) {
                    if active == true, enabled {
                        Circle().fill(theme.accent).frame(width: 4, height: 4).offset(y: 4)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius, tint: theme.primaryText))
        .disabled(!enabled)
        .allowsHitTesting(enabled)   // no highlight on hover either
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(active.map { $0 ? "On" : "Off" } ?? "")
    }

    private func message(_ text: String, button: String?, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s * k) {
            Spacer(minLength: 0)
            Text(text).font(.notch(widgetStyle ? .callout : .body, k).weight(.semibold)).foregroundStyle(theme.secondaryText)
                .lineLimit(2)
                .padding(.trailing, widgetStyle ? (DeviceCircleButton.size + Spacing.xs) * k : 0)
            if let button {
                Button(action: action) { Text(button).lineLimit(1).minimumScaleFactor(0.8) }
                    .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius, filled: true, tint: theme.primaryText))
                    .font(.notch(widgetStyle ? .subheadline : .callout, k).weight(.semibold))
                    .foregroundStyle(theme.primaryText)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Plain button with a soft highlight on hover and press.
struct NotchButtonStyle: ButtonStyle {
    let radius: CGFloat
    var filled = false
    /// Extra inner padding for filled buttons. Off when the label sets its own size (tool panels).
    var padded = true
    /// Colour of the highlight: the theme's primary text colour, so it suits the theme.
    var tint: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        NotchButtonBody(configuration: configuration, radius: radius, filled: filled, padded: padded, tint: tint)
    }
}

/// Holds the hover state in a real view (state stored on a ButtonStyle isn't reliably kept).
private struct NotchButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let radius: CGFloat
    let filled: Bool
    let padded: Bool
    let tint: Color
    @State private var hovering = false
    @Environment(\.notchGlassControls) private var glass
    @Environment(\.notchGlassScheme) private var glassScheme
    @Environment(\.notchClassicGlass) private var classicGlass

    var body: some View {
        configuration.label
            .padding(.horizontal, filled && padded ? Spacing.m : 0)
            .padding(.vertical, filled && padded ? Spacing.xs : 0)
            .background { background }
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .contentShape(Rectangle())
            .notchHover { hovering = $0 }
            .animation(Motion.feedback, value: hovering)
            .animation(Motion.feedback, value: configuration.isPressed)
    }

    /// Filled buttons are Liquid Glass with "Glass buttons" (macOS 26); hover/press still add a soft
    /// highlight on top so the feedback matches the other buttons.
    @ViewBuilder private var background: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26, *), glass, filled {
            ZStack {
                Color.clear.glassEffect(.regular.interactive(), in: shape)
                    .environment(\.colorScheme, glassScheme)
                shape.fill(tint.opacity(fill - Highlight.filled))
                GlassBevel(shape: shape)
            }
        } else {
            shape.fill(tint.opacity(fill))
                .overlay { if classicGlass, filled { GlassBevel(shape: shape).opacity(0.5) } }
        }
    }

    private var fill: Double {
        if configuration.isPressed { return Highlight.pressed }
        if hovering { return filled ? Highlight.selected : Highlight.hover }
        return filled ? Highlight.filled : 0
    }
}
