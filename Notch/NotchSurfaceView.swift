import SwiftUI

/// Everything drawn behind the notch content, in the notch shape: shadow and background.
/// Solid themes: black fill + artwork/fallback colour (unchanged since v0.2).
/// Liquid Glass themes: real glass on macOS 26+, a blurred material on macOS 14/15.
struct NotchSurfaceView: View {
    let shape: NotchShape
    let theme: Theme
    let isOpen: Bool
    /// The cover's dominant colour while music is active, nil otherwise.
    let artwork: RGBColor?
    /// System Settings › Accessibility › Display › Reduce transparency: glass becomes the solid look.
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// The theme's glass shade, resolved against the Mac's light/dark mode (set by NotchView).
    @Environment(\.notchGlassScheme) private var glassScheme
    /// "Floating widgets": open, there's no background panel at all.
    @Environment(\.notchFloating) private var floating

    var body: some View {
        if theme.isGlass && !reduceTransparency {
            glassSurface
        } else {
            solidSurface
        }
    }

    // MARK: Solid

    private var solidSurface: some View {
        ZStack {
            shape
                .fill(Color.black)
                .opacity(isOpen && floating ? 0 : 1)   // the widgets have their own backgrounds
                .shadow(color: theme.shadowColor.opacity(isOpen && !floating && theme.shadowEnabled ? theme.shadowOpacity : 0),
                        radius: theme.shadowRadius, y: theme.shadowYOffset)
            NotchBackgroundView(theme: theme, color: theme.solidTint(artwork: artwork))
                .clipShape(shape)
                .opacity(isOpen && !floating ? 1 : 0)   // closed is always pure black
        }
    }

    // MARK: Glass

    /// Glass shows when open, and when closed only if the theme asks for it.
    private var glassShown: Bool { (isOpen && !floating) || (!isOpen && theme.glassWhenClosed) }

    private var glassSurface: some View {
        let tint = theme.glassTint(artwork: artwork)
        let fullGlass = GlassSupport.isFullGlassAvailable
        return ZStack {
            // The theme's shadow, cut out under the shape so it doesn't darken the glass.
            OuterShadow(shape: shape, theme: theme)
                .opacity(isOpen && !floating && theme.shadowEnabled ? 1 : 0)
            ZStack {
                ZStack {
                    if #available(macOS 26, *), fullGlass {
                        // Tinted by the system (v0.6), so its own edge highlights stay on top.
                        LiquidGlassSurface(shape: shape, glass: theme.glass(tint: tint))
                            // Light glass only when open: closed, it stays dark around the camera.
                            .environment(\.colorScheme, isOpen ? glassScheme : .dark)
                    } else {
                        shape.fill(.ultraThinMaterial)   // macOS 14/15 fallback
                    }
                    // Legibility layer (keeps white text readable over bright windows), plus the
                    // tint as a layer where the system doesn't tint the glass.
                    shape.fill(Color.black.opacity(theme.glassDimming))
                    if !fullGlass || !theme.systemTintsGlass, let tint { shape.fill(tint) }
                }
                // Clear ↔ Tinted: fading the frosted glass lets what's behind show through sharply.
                .opacity(theme.glassLayerOpacity)
                // The same bevelled edge as the widgets, not faded by the transparency.
                if fullGlass { NotchBevel(shape: shape).opacity(isOpen ? 1 : 0) }
            }
            .opacity(glassShown ? 1 : 0)
            // Closed without glass: black like the physical notch, fading into the glass as it opens.
            shape.fill(Color.black)
                .opacity(glassShown || (isOpen && floating) ? 0 : 1)
        }
    }
}

/// Liquid Glass in the notch shape (macOS 26). The glass sits in a GlassEffectContainer with a
/// stable glassEffectID, and its shape is animated frame by frame with the open/close springs,
/// so the glass stretches and flows into the new shape instead of cross-fading.
@available(macOS 26, *)
private struct LiquidGlassSurface: View {
    let shape: NotchShape
    let glass: Glass
    @Namespace private var namespace

    var body: some View {
        GlassEffectContainer {
            Color.clear
                .modifier(AnimatedGlassShape(shape: shape, glass: glass))
                .glassEffectID("notch", in: namespace)
        }
    }
}

/// Re-applies the glass on every animation frame with the in-between shape. (Passing the shape
/// straight to glassEffect isn't guaranteed to interpolate it; this keeps the glass exactly on
/// the shape the content is clipped to.)
@available(macOS 26, *)
private struct AnimatedGlassShape: ViewModifier, Animatable {
    var shape: NotchShape
    let glass: Glass

    nonisolated var animatableData: NotchShape.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }

    func body(content: Content) -> some View {
        content.glassEffect(glass, in: shape)
    }
}


/// The bevelled edge of the open Classic notch: GlassBevel's lines along the sides and the bottom. The
/// light gets stronger towards the bottom, where the edge faces the viewer.
private struct NotchBevel: View {
    let shape: NotchShape

    var body: some View {
        GeometryReader { geo in
            ZStack {
                NotchEdge(shape: shape, inset: 3).stroke(Color.white.opacity(0.14), lineWidth: 5).blur(radius: 3)
                NotchEdge(shape: shape, inset: 1.5).stroke(Color.black.opacity(0.35), lineWidth: 1.2).blur(radius: 0.6)
                NotchEdge(shape: shape, inset: 0.5).stroke(LinearGradient(stops: [
                    .init(color: .white.opacity(0.10), location: 0),
                    .init(color: .white.opacity(0.28), location: 0.55),
                    .init(color: .white.opacity(0.75), location: 1),
                ], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: shape.height / max(1, geo.size.height))), lineWidth: 1)
            }
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

/// The theme's shadow drawn only outside the shape (a see-through surface would show it inside).
/// As soft as the widgets' shadow (FloatingShadow).
private struct OuterShadow: View {
    let shape: NotchShape
    let theme: Theme

    var body: some View {
        shape
            .fill(Color.black)
            .shadow(color: theme.shadowColor.opacity(theme.shadowOpacity * 0.8), radius: min(40, theme.shadowRadius * 3), y: theme.shadowYOffset * 1.25)
            .mask {
                Rectangle()
                    .overlay { shape.fill(Color.black).blendMode(.destinationOut) }
                    .compositingGroup()
            }
    }
}
