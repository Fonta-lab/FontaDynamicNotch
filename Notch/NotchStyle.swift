import SwiftUI
import AppKit

/// Spacing inside the notch, on Apple's 4/8 pt grid. Same kind of gap = same constant everywhere.
enum Spacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
}

/// Strength of the soft fills behind buttons and panels. They're drawn in the theme's primary
/// text colour, so a theme with dark text gets dark highlights.
enum Highlight {
    /// Resting fill of panels and groups (tool panel, shelf, drop zones, Home/Files pair).
    static let panel = 0.08
    /// Resting fill of filled buttons (tool panel buttons, "Open Spotify").
    static let filled = 0.10
    static let hover = 0.12
    /// Selected item (current tool, tab, timer chip, shelf file) and active drop target.
    static let selected = 0.18
    static let pressed = 0.22
}

extension Theme {
    /// Panels inside the notch (tool panel, shelf, drop zones). Their buttons sit `Spacing.s` in,
    /// so the panel corner is the button corner plus that gap: the two curves stay concentric
    /// and follow the theme's "Buttons" corner setting.
    var panelRadius: CGFloat { buttonRadius + Spacing.s }

    /// The theme's button corner, but never more than half the button's height (it'd be a capsule).
    func buttonRadius(height: CGFloat) -> CGFloat { min(buttonRadius, height / 2) }
}

extension EnvironmentValues {
    /// True when real Liquid Glass is used for widgets and filled buttons (Widget style, macOS 26).
    @Entry var notchGlassControls = false
    /// Classic with Liquid Glass: panels and filled buttons get a fine glass edge, without being glass.
    @Entry var notchClassicGlass = false
    /// Light or dark look of that glass (the theme's Glass shade).
    @Entry var notchGlassScheme: ColorScheme = .dark
    /// Widget style: no background panel when open, the widgets float on their own.
    @Entry var notchFloating = false
    /// How floating widgets and pills are drawn.
    @Entry var notchWidgetLook = WidgetLook()
    /// The music to show; nil = the real player.
    @Entry var notchMusic: (any MusicPlaying)? = nil
    /// True in the preview in Settings.
    @Entry var notchIsPreview = false
    /// Size of what's inside the widgets (1 = 100 %, always 1 in Classic).
    @Entry var notchScale: CGFloat = 1
}

/// Liquid Glass on macOS 26; a blurred material before; opaque with Reduce Transparency.
enum WidgetSurface: Sendable {
    case glass, material, opaque
    /// The opaque fill: a little lighter than black, so widgets stand out on a dark desktop.
    static let opaqueFill = Color(white: 0.13)
}

/// The look of the floating widgets and pills.
struct WidgetLook {
    /// What they're made of on this Mac.
    var surface = WidgetSurface.glass
    /// Already at its strength (nil = none).
    var tint: Color?
    /// For the glass, its transparency and the shadow.
    var theme = Theme.default
}

extension Font {
    /// A macOS text style at the notch's scale.
    static func notch(_ style: NSFont.TextStyle, _ scale: CGFloat) -> Font {
        .system(size: NSFont.preferredFont(forTextStyle: style).pointSize * scale)
    }
}

/// A soft shadow under a floating widget, drawn only outside its shape (glass is see-through).
struct FloatingShadow<S: Shape>: View {
    let shape: S
    /// Settings › Appearance › Shadow. A widget is smaller than the whole notch and floats higher, so
    /// its shadow is softer: at the default settings this is black at 28 %, blur 12, 5 pt down.
    let theme: Theme

    var body: some View {
        let blur = min(40, theme.shadowRadius * 3)
        shape
            .fill(Color.black)
            .shadow(color: theme.shadowColor.opacity(theme.shadowEnabled ? theme.shadowOpacity * 0.8 : 0),
                    radius: blur, y: theme.shadowYOffset * 1.25)
            .mask {
                Rectangle().padding(-80)
                    .overlay { shape.fill(Color.black).blendMode(.destinationOut) }
                    .compositingGroup()
            }
            .allowsHitTesting(false)
    }
}

/// Apple-style pop-up for floating widgets: each one springs out from the top with a little bounce,
/// one after the other (`index` sets the order). With Reduce Motion it's a short fade.
struct PopIn: ViewModifier {
    let index: Int
    @Environment(\.notchFloating) private var floating
    @State private var shown = false

    func body(content: Content) -> some View {
        let on = shown || !floating
        content
            .scaleEffect(on ? 1 : (Motion.reduceMotion ? 1 : 0.72), anchor: .top)
            .offset(y: on || Motion.reduceMotion ? 0 : -10)
            .opacity(on ? 1 : 0)
            .onAppear {
                guard floating, !shown else { return }
                // The Open spring from Settings › Animations, one widget after the other.
                let animation = Motion.reduceMotion
                    ? Motion.reducedFade
                    : SettingsStore.shared.settings.animations.open.animation.delay(0.035 * Double(index))
                withAnimation(animation) { shown = true }
            }
    }
}

extension View {
    func popIn(_ index: Int) -> some View { modifier(PopIn(index: index)) }
}

/// The bevelled edge of Control Center's glass tiles: a bright line along the top and bottom, a
/// slightly dark band just inside it and a soft glow that gives the edge thickness. The public glass
/// API draws a much flatter edge, so this is drawn on top (matched by eye against Control Center on
/// macOS 27, v0.6).
struct GlassBevel<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        ZStack {
            shape.inset(by: 3).stroke(Color.white.opacity(0.12), lineWidth: 5).blur(radius: 3)
            shape.inset(by: 1.5).stroke(Color.black.opacity(0.35), lineWidth: 1.2).blur(radius: 0.6)
            shape.inset(by: 0.5).stroke(LinearGradient(stops: [
                .init(color: .white.opacity(0.85), location: 0),
                .init(color: .white.opacity(0.22), location: 0.28),
                .init(color: .white.opacity(0.10), location: 0.6),
                .init(color: .white.opacity(0.55), location: 1),
            ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

/// Background of a panel or group inside the notch: in Widget a floating surface with the theme's
/// tint, otherwise the soft fill in the theme's text colour.
struct NotchPanelBackground<S: InsettableShape>: View {
    let shape: S
    let tint: Color
    var strength: Double = Highlight.panel
    @Environment(\.notchGlassScheme) private var scheme
    @Environment(\.notchFloating) private var floating
    @Environment(\.notchWidgetLook) private var look
    @Environment(\.notchClassicGlass) private var classicGlass

    var body: some View {
        if floating {
            if #available(macOS 26, *), look.surface == .glass {
                ZStack {
                    Color.clear.glassEffect(look.theme.glass(tint: look.tint), in: shape)
                        .environment(\.colorScheme, scheme)
                    if !look.theme.systemTintsGlass, let tint = look.tint { shape.fill(tint) }
                }
                    .opacity(look.theme.glassLayerOpacity)
                    .overlay { GlassBevel(shape: shape) }
                    .background { FloatingShadow(shape: shape, theme: look.theme) }
            } else {
                ZStack {
                    ZStack {
                        if look.surface == .opaque {
                            shape.fill(WidgetSurface.opaqueFill)
                        } else {
                            shape.fill(.ultraThinMaterial)
                            shape.fill(Color.black.opacity(look.theme.glassDimming))
                        }
                        if let tint = look.tint { shape.fill(tint) }
                    }
                    .opacity(look.surface == .opaque ? 1 : look.theme.glassLayerOpacity)
                    // A drop target lights up here too.
                    if strength > Highlight.panel { shape.fill(tint.opacity(strength - Highlight.panel)) }
                    shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                }
                .background { FloatingShadow(shape: shape, theme: look.theme) }
            }
        } else {
            shape.fill(tint.opacity(strength))
                .overlay { if classicGlass { GlassBevel(shape: shape).opacity(0.5) } }
        }
    }
}

/// Height of every button in the open notch's top bar.
enum TopBarMetrics {
    static let itemHeight: CGFloat = 24
    /// Widget style: a pill around the buttons.
    static let pillHeight: CGFloat = itemHeight + Spacing.xxs * 2
    /// The left pill with every button, and both brightness sliders open while one takes over from the other.
    static let widestPill: CGFloat = 272
}

/// Small animations inside the notch. The big ones (open, close, wings, tabs…) are the user's
/// springs from Settings › Animations.
/// With Reduce Motion on (System Settings › Accessibility › Display) every one of them, and every
/// user spring, becomes a short fade.
enum Motion {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// What replaces springs, bounces and scales when Reduce Motion is on.
    static let reducedFade = Animation.easeOut(duration: 0.15)

    /// Hover, press, toggle: a quick spring with a hint of bounce.
    static var feedback: Animation { reduceMotion ? reducedFade : .snappy(duration: 0.18) }
    /// Small things appearing or changing (output list, lap list, drop targets): smooth, no bounce.
    static var change: Animation { reduceMotion ? reducedFade : .smooth(duration: 0.3) }
    /// The open content waits this long, so the notch starts growing before the content shows.
    static let contentDelay: Double = 0.05
    /// Content leaving on close: quicker than the shape, so it's gone before the notch shrinks.
    static var contentOut: Animation { reduceMotion ? reducedFade : .smooth(duration: 0.15) }
}
