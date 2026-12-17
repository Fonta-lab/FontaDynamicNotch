import SwiftUI

struct NotchView: View {
    let model: NotchViewModel
    private var settings: AppSettings { SettingsStore.shared.settings }
    private var spotify: SpotifyService { .shared }
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Namespace private var coverNamespace

    var body: some View {
        let g = model.geometry
        let t = model.theme
        let open = model.isOpen
        let half = g.notchRect.width / 2
        // Floating widgets: the notch itself doesn't grow when open (it goes back to the bare notch),
        // only the widgets move, so no big rectangle shows while opening or closing.
        let grows = open && !floating
        let left = grows ? g.openRect.width / 2 : half + (open ? 0 : model.leftWingWidth)
        let right = grows ? g.openRect.width / 2 : half + (open ? 0 : model.rightWingWidth)
        let height = grows ? g.openRect.height : g.closedHeight
        let topR = grows ? min(t.topFilletRadius, NotchGeometry.margin) : 0
        let bottomR = grows ? t.openBottomRadius : t.closedBottomRadius
        let visible = open || model.wingsVisible || model.showsClosedShape
        // The panel is centred on the notch, so the shape's centre line is the notch centre.
        let shape = NotchShape(left: left, right: right, height: height, topRadius: topR, bottomRadius: bottomR)

        ZStack(alignment: .topLeading) {
            // Shadow + black/artwork background, or Liquid Glass (Theme.surfaceStyle).
            NotchSurfaceView(shape: shape, theme: t, isOpen: open,
                             artwork: spotify.isMusicActive ? spotify.artworkColor : nil)

            ZStack(alignment: .topLeading) {
                if open {
                    OpenContentView(model: model, settings: settings, coverNamespace: coverNamespace)
                        // On light glass, icons and text get a soft shadow so they look pressed
                        // into the glass, like Control Center (and stay readable on bright glass).
                        .shadow(color: .black.opacity(glassControls ? 0.3 : 0), radius: 1.5, y: 1)
                        .frame(width: g.openRect.width, height: g.openRect.height)
                        .offset(x: g.openRect.minX)
                        .transition(contentTransition)
                } else if model.wingsVisible {
                    ClosedWingsView(model: model, settings: settings, coverNamespace: coverNamespace)
                        .transition(.opacity)
                }
            }
            .frame(width: g.panelFrame.width, height: g.panelFrame.height, alignment: .topLeading)
            // Floating widgets aren't inside a shape, so they (and their shadows) aren't clipped.
            .clipShape(floating ? AnyShape(Rectangle()) : AnyShape(shape))
        }
        .opacity(visible ? 1 : 0)
        .animation(settings.animations.wings.animation, value: WingKey(left: model.leftWingWidth, right: model.rightWingWidth))
        .overlay(alignment: .topLeading) {
            if model.showDebugOverlay { DebugOverlayView(model: model) }
        }
        .frame(width: g.panelFrame.width, height: g.panelFrame.height, alignment: .topLeading)
        // Glass and materials use their dark look, made for white text (same look as the black notch).
        .environment(\.colorScheme, t.isGlass ? .dark : colorScheme)
        .environment(\.notchGlassControls, glassControls)
        .environment(\.notchGlassScheme, t.glassColorScheme(system: colorScheme))
        .environment(\.notchFloating, floating)
        .environment(\.notchPointer, model.pointer)
        .environment(\.notchActions, NotchActions(
            setCloseBlocker: { [model] blocker, on in model.blockerHandler?(blocker, on) },
            dismissToken: model.dismissToken))
    }

    /// "Control Center style": glass tiles and buttons, and icons that look pressed into the glass.
    private var glassControls: Bool {
        let t = model.theme
        return t.isGlass && t.glassButtons && GlassSupport.isFullGlassAvailable && !reduceTransparency
    }

    private var floating: Bool { glassControls && model.theme.floatingWidgets }

    private struct WingKey: Equatable { let left: CGFloat; let right: CGFloat }

    /// The notch grows first and the content follows a moment later, scaling up slightly from the
    /// top; on close the content fades out quickly, before the shape has shrunk around it.
    private var contentTransition: AnyTransition {
        if Motion.reduceMotion { return .opacity }
        if floating {
            // Each widget springs out on its own (PopIn); closing, they all shrink back into the notch.
            return .asymmetric(
                insertion: .identity,
                removal: .opacity.combined(with: .scale(scale: 0.6, anchor: .top))
                    .animation(settings.animations.close.animation))
        }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.95, anchor: .top))
                .animation(settings.animations.open.animation.delay(Motion.contentDelay)),
            removal: .opacity.animation(Motion.contentOut))
    }

}

/// Everything inside the open notch: the top bar and the Home tab (or the alarm while ringing).
struct OpenContentView: View {
    let model: NotchViewModel
    let settings: AppSettings
    let coverNamespace: Namespace.ID
    @Environment(\.notchGlassControls) private var glassControls
    private var alarm: AlarmService { .shared }

    var body: some View {
        let theme = model.theme
        VStack(spacing: 0) {
            TopBarView(geometry: model.geometry.relativeToOpenRect, theme: theme, settings: settings,
                       showScreenBrightness: model.showsScreenBrightness,
                       showKeyboardBrightness: model.showsKeyboardBrightness,
                       tab: model.tab,
                       onSelectTab: { tab in withAnimation(settings.animations.tabSwitch.animation) { model.tab = tab } })
            Group {
                if alarm.isRinging {
                    AlarmView(theme: theme)
                        .background {
                            NotchPanelBackground(shape: RoundedRectangle(cornerRadius: theme.panelRadius + 6,
                                                                         style: .continuous),
                                                 tint: theme.primaryText, strength: 0)
                                .padding(-6)
                        }
                        .popIn(1)
                        .transition(.opacity)
                } else if model.tab == .files {
                    FilesTabView(theme: theme)
                        .transition(.opacity)
                } else {
                    // Music block centred vertically against the (full-height) tool panel.
                    HStack(alignment: .center, spacing: Spacing.m) {
                        MediaPanelView(theme: theme, settings: settings, coverNamespace: coverNamespace)
                            // With glass tiles the music sits in its own tile, like Control Center's
                            // music tile, padded so the cover's corner is concentric with the tile's.
                            .padding(glassControls ? MusicTile.inset : 0)
                            .frame(maxHeight: .infinity)   // same height as the tool panel
                            // The tile and the controls pop in; the cover doesn't, it grows out of the
                            // small cover beside the closed notch (see MediaPanelView).
                            .background {
                                NotchPanelBackground(shape: RoundedRectangle(cornerRadius: theme.panelRadius,
                                                                             style: .continuous),
                                                     tint: theme.primaryText, strength: 0)
                                    .popIn(1)
                            }
                        // Hidden when every tool is turned off in Settings › Layout & Modules.
                        if !settings.visibleTools.isEmpty {
                            ToolPanelView(theme: theme, spring: settings.animations.tabSwitch.animation,
                                          visibleTools: settings.visibleTools)
                                .frame(width: 172)
                                .popIn(2)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, Spacing.l)   // same leading edge as the top bar
            .padding(.top, Spacing.s)
            // Glass tiles need their inner padding: they take some of the bottom margin instead.
            .padding(.bottom, glassControls ? Spacing.s : Spacing.l)
        }
    }
}

/// Outlines of the computed rectangles (Settings › Advanced in M9; menu-bar Debug menu for now).
struct DebugOverlayView: View {
    let model: NotchViewModel

    var body: some View {
        let g = model.geometry
        ZStack(alignment: .topLeading) {
            outline(g.openRect, .blue)
            outline(model.hotZone, .red, fill: model.isMouseInside && !model.isOpen ? 0.35 : 0)
            outline(model.closedRect, .green)
            outline(g.notchRect, .yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.screenName) · \(g.hasRealNotch ? "real notch" : "fake notch")\(model.isBuiltin ? " · built-in" : "")")
                Text("notch \(Int(g.notchSize.width))×\(Int(g.notchSize.height)) · open \(Int(g.openRect.width))×\(Int(g.openRect.height))")
                Text("open: \(model.isOpen ? "yes" : "no") · mouse inside: \(model.isMouseInside ? "yes" : "no") · full screen: \(model.isFullscreenHidden ? "yes" : "no")")
                Text("keeping open: \(model.closeBlockers.isEmpty ? "–" : model.closeBlockers.map(\.rawValue).sorted().joined(separator: ", "))")
                Text("yellow notch · green closed · red hot zone · blue open").foregroundStyle(.secondary)
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.white)
            .padding(6)
            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
            .offset(x: g.openRect.minX + 8, y: g.openRect.maxY + 6)
        }
        .allowsHitTesting(false)
    }

    private func outline(_ r: CGRect, _ c: Color, fill: Double = 0) -> some View {
        Rectangle()
            .fill(c.opacity(fill))
            .overlay(Rectangle().stroke(c, lineWidth: 1))
            .frame(width: r.width, height: r.height)
            .offset(x: r.minX, y: r.minY)
    }
}

/// The music tile's inner padding with glass tiles.
enum MusicTile {
    static let inset: CGFloat = 6
}
