import SwiftUI

struct NotchView: View {
    let model: NotchViewModel
    private var settings: AppSettings { SettingsStore.shared.settings }
    private var music: any MusicPlaying { model.music }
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
        let bottomR = grows ? t.openCornerRadius * NotchShape.roundness : t.closedBottomRadius
        let visible = open || model.wingsVisible || model.showsClosedShape
        // The panel is centred on the notch, so the shape's centre line is the notch centre.
        let shape = NotchShape(left: left, right: right, height: height, topRadius: topR, bottomRadius: bottomR)

        ZStack(alignment: .topLeading) {
            if open, floating, surface == .glass, !model.isPreview {
                GlassRedraw().frame(width: g.panelFrame.width, height: g.panelFrame.height)
                    .accessibilityHidden(true)
            }
            // Shadow + black/artwork background, or Liquid Glass (Theme.surfaceStyle).
            NotchSurfaceView(shape: shape, theme: t, isOpen: open,
                             artwork: music.isMusicActive ? music.artworkColor : nil)

            ZStack(alignment: .topLeading) {
                if open {
                    OpenContentView(model: model, settings: settings, coverNamespace: coverNamespace)
                        // On light glass, icons and text get a soft shadow so they look pressed
                        // into the glass, like Control Center (and stay readable on bright glass).
                        .shadow(color: .black.opacity(floating ? 0.3 : 0), radius: 1.5, y: 1)
                        // Widget is laid out across the whole panel, centred on the notch.
                        .frame(width: floating ? g.panelFrame.width : g.openRect.width, height: g.openRect.height)
                        .offset(x: floating ? 0 : g.openRect.minX)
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
        .environment(\.notchClassicGlass, !floating && t.isGlass && surface == .glass)
        .environment(\.notchGlassScheme, t.glassColorScheme(system: colorScheme))
        .environment(\.notchFloating, floating)
        .environment(\.notchWidgetLook, WidgetLook(
            surface: surface, tint: floating ? t.glassTint(artwork: music.isMusicActive ? music.artworkColor : nil) : nil,
            theme: t))
        .environment(\.notchMusic, music)
        .environment(\.notchIsPreview, model.isPreview)
        .environment(\.notchSwipes, model.swipes)
        .environment(\.notchPointer, model.pointer)
        .environment(\.notchActions, NotchActions(
            setCloseBlocker: { [model] blocker, on in model.blockerHandler?(blocker, on) },
            dismissToken: model.dismissToken))
    }

    /// The Widget style: separate widgets and no panel, on every macOS version.
    private var floating: Bool { model.style == .widget }

    /// What those widgets are made of here.
    private var surface: WidgetSurface {
        reduceTransparency ? .opaque : GlassSupport.isFullGlassAvailable ? .glass : .material
    }

    /// Real glass buttons on the widgets.
    private var glassControls: Bool { floating && surface == .glass }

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

/// Everything inside the open notch: the top bar and the Home tab (or the Files tab, or the alarm
/// while ringing).
struct OpenContentView: View {
    let model: NotchViewModel
    let settings: AppSettings
    let coverNamespace: Namespace.ID
    private var alarm: AlarmService { .shared }
    private var isWidget: Bool { model.style == .widget }

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(model: model, theme: model.theme, settings: settings,
                       onSelectTab: { tab in withAnimation(settings.animations.tabSwitch.animation) { model.tab = tab } })
            if isWidget { widgetPage } else { classicPage }
        }
    }

    // MARK: Widget

    /// Fixed-size widgets in a row, centred under the notch. The Files tab and the alarm replace it.
    private var widgetPage: some View {
        let k = model.geometry.scale
        let theme = model.theme.forWidgets(scale: k)
        let pageWidth = model.geometry.pageRect.width - WidgetMetrics.sideMargin * 2 * k
        return Group {
            if alarm.isRinging, !model.isPreview {
                AlarmView(theme: theme)
                    .padding(.horizontal, Spacing.l * k)
                    .frame(width: pageWidth)
                    .background { NotchPanelBackground(shape: widgetShape(theme), tint: theme.primaryText) }
                    .popIn(1)
                    .transition(.opacity)
            } else if model.tab == .files {
                FilesTabView(theme: theme)
                    .frame(width: pageWidth)
                    .transition(.opacity)
            } else {
                widgetRow(theme: theme, k: k)
                    .transition(.opacity)
            }
        }
        .frame(height: WidgetMetrics.height * k)
        .padding(.vertical, WidgetMetrics.verticalMargin * k)
        .environment(\.notchScale, k)
    }

    /// Each widget is placed by hand (not in an HStack), so they glide past each other when reordered.
    private func widgetRow(theme: Theme, k: CGFloat) -> some View {
        let widgets = settings.visibleWidgets
        let slots = WidgetMetrics.slots(widgets)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(widgets.enumerated()), id: \.element) { i, widget in
                let dragged = model.draggedWidget?.widget == widget
                // On whole pixels, so the text stays sharp.
                let x = dragged ? model.draggedWidget?.x ?? 0 : ((slots[widget] ?? 0) * k * 2).rounded() / 2
                self.widget(widget, order: i + 1, theme: theme)
                    .frame(width: WidgetMetrics.width(widget) * k)
                    .offset(x: x)
                    .zIndex(dragged ? 1 : 0)
                    .animation(dragged ? nil : Motion.change, value: RowKey(order: widgets, dragged: dragged))
            }
        }
        .frame(width: WidgetMetrics.rowWidth(widgets) * k, alignment: .topLeading)
    }

    private struct RowKey: Equatable { let order: [NotchWidget]; let dragged: Bool }

    /// `order` is the widget's place in the pop-in.
    @ViewBuilder private func widget(_ widget: NotchWidget, order: Int, theme: Theme) -> some View {
        switch widget {
        case .media:
            // The widget and its controls pop in; the cover doesn't, it grows out of the small cover
            // beside the closed notch.
            MediaPanelView(theme: theme, settings: settings, coverNamespace: coverNamespace, popOrder: order)
                .background {
                    NotchPanelBackground(shape: widgetShape(theme), tint: theme.primaryText).popIn(order)
                }
        case .timer:
            ToolPanelView(theme: theme, spring: settings.animations.tabSwitch.animation)
                .popIn(order)
        case .calendar:
            CalendarPanelView(theme: theme)
                .popIn(order)
        }
    }

    private func widgetShape(_ theme: Theme) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous)
    }

    // MARK: Classic

    private var classicPage: some View {
        let theme = model.theme
        return Group {
            if alarm.isRinging, !model.isPreview {
                AlarmView(theme: theme)
                    .transition(.opacity)
            } else if model.tab == .files {
                FilesTabView(theme: theme)
                    .transition(.opacity)
            } else {
                // Music block centred vertically against the (full-height) tool panel.
                HStack(alignment: .center, spacing: Spacing.m) {
                    MediaPanelView(theme: theme, settings: settings, coverNamespace: coverNamespace)
                        .frame(maxHeight: .infinity)   // same height as the tool panel
                    ToolPanelView(theme: theme, spring: settings.animations.tabSwitch.animation)
                        .frame(width: WidgetMetrics.classicToolWidth)
                        .padding(.bottom, -ToolPanelView.classicOverhang)
                    if settings.classicCalendar {
                        CalendarPanelView(theme: theme)
                            .frame(width: WidgetMetrics.classicCalendarWidth)
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, Spacing.l)   // same leading edge as the top bar
        .padding(.top, Spacing.s)
        .padding(.bottom, Spacing.l)
    }
}

/// Outlines of the computed rectangles (Settings › Advanced in M9; menu-bar Debug menu for now).
struct DebugOverlayView: View {
    let model: NotchViewModel

    var body: some View {
        let g = model.geometry
        ZStack(alignment: .topLeading) {
            if g.pageRect != g.openRect { outline(g.pageRect, .blue.opacity(0.4)) }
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
