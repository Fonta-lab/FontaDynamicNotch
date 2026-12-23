import SwiftUI
import AppKit

/// The live preview at the top of Settings › Appearance: the real notch views, scaled to fit, over a
/// wallpaper. Widgets can be dragged to reorder them.
///
/// macOS draws glass differently inside a normal window than in a floating panel (much more
/// see-through). So the notch sits in its own small transparent panel attached to the window, like the
/// real one, and the glass comes out the same. That panel ignores the mouse, so nothing in the preview
/// can control the music, the timers or the reminders.
struct NotchPreview: View {
    static let height: CGFloat = 212
    @State private var model: NotchViewModel?
    @State private var closed = false
    @State private var drag: Drag?
    private var settings: AppSettings { SettingsStore.shared.settings }

    /// The dragged widget and the place it was picked up from.
    private struct Drag { let widget: NotchWidget; let start: CGFloat }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomTrailing) {
                PreviewWallpaper()
                if let model {
                    let scale = scale(for: model.geometry, in: geo.size)
                    PreviewPanelAnchor(frame: geo.frame(in: .global), content: AnyView(
                        PreviewContent(model: model, scale: scale)
                            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                            .clipped()))
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(reorder(model: model, scale: scale, width: geo.size.width))
                        .accessibilityHidden(true)   // the arrows below do the same
                }
                Picker("Preview", selection: $closed) {
                    Text("Open").tag(false)
                    Text("Closed").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                .padding(Spacing.s)
            }
        }
        .frame(height: Self.height)
        .onAppear(perform: updateModel)
        .onChange(of: settings) { updateModel() }
        .onChange(of: closed) { _, closed in
            withAnimation(closed ? settings.animations.close.animation : settings.animations.open.animation) {
                model?.isOpen = !closed
            }
        }
    }

    /// Measured on the screen with the notch, so the proportions are the real ones.
    private func updateModel() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        let g = NotchGeometry.compute(screen: screen, settings: settings, knownNotchWidth: nil)
        if let model {
            if model.geometry != g { model.geometry = g }
        } else {
            let m = NotchViewModel(geometry: g, screenName: "", isBuiltin: true, settings: AppSettings(), isPreview: true)
            m.isOpen = !closed
            model = m
        }
    }

    private func scale(for g: NotchGeometry, in size: CGSize) -> CGFloat {
        let width = g.openRect.width + NotchGeometry.margin * 2
        return min(0.9, size.width / width, (size.height - 14) / g.openRect.height)
    }

    // MARK: Reordering

    private func reorder(model: NotchViewModel, scale: CGFloat, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { g in
                guard settings.appStyle == .widget, model.isOpen else { return }
                let k = model.geometry.scale
                let shown = settings.visibleWidgets
                let slots = WidgetMetrics.slots(shown)
                if drag == nil {
                    // From the preview's points to points in the row.
                    let x = ((g.startLocation.x - width / 2) / scale + WidgetMetrics.rowWidth(shown) * k / 2) / k
                    guard g.startLocation.y / scale > model.geometry.notchRect.height,
                          let w = shown.first(where: { x >= slots[$0]! && x <= slots[$0]! + WidgetMetrics.width($0) }) else { return }
                    drag = Drag(widget: w, start: slots[w]!)
                }
                guard let drag else { return }
                let x = drag.start + g.translation.width / scale / k
                model.draggedWidget = (drag.widget, x * k)
                let order = Self.order(shown, moving: drag.widget, to: x)
                if order != shown { SettingsStore.shared.settings.reorderVisibleWidgets(order) }
            }
            .onEnded { _ in
                drag = nil
                model.draggedWidget = nil
            }
    }

    /// The order in which the widget's own slot is closest to where it's being held.
    static func order(_ shown: [NotchWidget], moving widget: NotchWidget, to x: CGFloat) -> [NotchWidget] {
        let others = shown.filter { $0 != widget }
        let options = (0...others.count).map { i -> [NotchWidget] in
            var o = others
            o.insert(widget, at: i)
            return o
        }
        return options.min { abs(WidgetMetrics.slots($0)[widget]! - x) < abs(WidgetMetrics.slots($1)[widget]! - x) } ?? shown
    }
}

/// The real notch views at the preview's scale.
private struct PreviewContent: View {
    let model: NotchViewModel
    let scale: CGFloat

    var body: some View {
        let g = model.geometry
        NotchView(model: model)
            .overlay(alignment: .top) {
                // The camera housing: on the real screen there are no pixels here.
                if g.hasRealNotch {
                    NotchShape(left: g.notchRect.width / 2, right: g.notchRect.width / 2, height: g.notchRect.height,
                               topRadius: 0, bottomRadius: 10)
                        .fill(Color.black)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: g.panelFrame.width, height: g.panelFrame.height)
            .scaleEffect(scale, anchor: .top)
            .frame(width: 0, height: 0, alignment: .top)   // the scaled drawing decides nothing about the layout
            .accessibilityHidden(true)
    }
}

/// Soft shapes and a few sharp edges, so the glass, its tint and its transparency are easy to judge.
private struct PreviewWallpaper: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        Canvas { ctx, size in
            let all = Path(CGRect(origin: .zero, size: size))
            let colors: [Color] = dark
                ? [Color(red: 0.07, green: 0.12, blue: 0.30), Color(red: 0.30, green: 0.14, blue: 0.42), Color(red: 0.75, green: 0.32, blue: 0.30)]
                : [Color(red: 0.36, green: 0.66, blue: 0.93), Color(red: 0.62, green: 0.62, blue: 0.92), Color(red: 0.98, green: 0.72, blue: 0.55)]
            ctx.fill(all, with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            func hill(_ base: CGFloat, _ lift: CGFloat, _ color: Color) {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: size.height))
                p.addLine(to: CGPoint(x: 0, y: size.height * base))
                p.addCurve(to: CGPoint(x: size.width, y: size.height * (base - 0.12)),
                           control1: CGPoint(x: size.width * 0.3, y: size.height * (base - lift)),
                           control2: CGPoint(x: size.width * 0.6, y: size.height * (base + lift)))
                p.addLine(to: CGPoint(x: size.width, y: size.height))
                ctx.fill(p, with: .color(color))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: size.width * 0.70, y: size.height * 0.16, width: 74, height: 74)),
                     with: .color(.white.opacity(dark ? 0.75 : 0.9)))
            hill(0.62, 0.30, Color(red: 0.16, green: 0.42, blue: 0.62).opacity(dark ? 0.75 : 0.6))
            hill(0.82, 0.22, Color(red: 0.09, green: 0.28, blue: 0.40).opacity(dark ? 0.95 : 0.8))
        }
        .accessibilityHidden(true)
    }
}

/// Keeps a transparent panel exactly over this spot of the window.
private struct PreviewPanelAnchor: NSViewRepresentable {
    /// Only here so a move of this spot inside the window updates the panel.
    let frame: CGRect
    let content: AnyView

    func makeNSView(context: Context) -> AnchorView { AnchorView(content: content) }

    func updateNSView(_ view: AnchorView, context: Context) {
        view.host.rootView = content
        view.place()
    }

    static func dismantleNSView(_ view: AnchorView, coordinator: ()) { view.detach() }

    final class AnchorView: NSView {
        let host: NSHostingView<AnyView>
        private var panel: PreviewPanel?
        private var resizeObserver: NSObjectProtocol?

        init(content: AnyView) {
            host = NSHostingView(rootView: content)
            host.sizingOptions = []
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        /// Clicks go to the SwiftUI views of the window.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            detach()
            guard let window else { return }
            let p = PreviewPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.contentView = host
            panel = p
            place()
            window.addChildWindow(p, ordered: .above)   // from here on it moves, hides and closes with the window
            resizeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResizeNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.place() }
            }
        }

        override func layout() {
            super.layout()
            place()
        }

        func place() {
            guard let window, let panel, bounds.width > 0, bounds.height > 0 else { return }
            let r = window.convertToScreen(convert(bounds, to: nil))
            if panel.frame != r { panel.setFrame(r, display: true) }
        }

        func detach() {
            if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
            resizeObserver = nil
            guard let panel else { return }
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
            panel.contentView = nil
            self.panel = nil
        }
    }
}

private final class PreviewPanel: NSPanel {
    override init(contentRect: NSRect, styleMask style: NSWindow.StyleMask, backing: NSWindow.BackingStoreType, defer flag: Bool) {
        super.init(contentRect: contentRect, styleMask: style, backing: backing, defer: flag)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        setAccessibilityElement(false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
