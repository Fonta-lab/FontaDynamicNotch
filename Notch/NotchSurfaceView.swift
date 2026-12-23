import SwiftUI

/// Everything drawn behind the notch content, in the notch shape: shadow and background.
/// Solid themes: black fill + artwork/fallback colour (unchanged since v0.2).
/// Liquid Glass themes: real glass on macOS 26+, a blurred material on macOS 14/15.
/// Used by the notch itself and by the live preview in Settings › Appearance.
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
            NotchBackgroundView(theme: theme, color: solidBackground)
                .clipShape(shape)
                .opacity(isOpen && !floating ? 1 : 0)   // closed is always pure black
        }
    }

    private var solidBackground: Color? {
        guard theme.useArtworkColor, let artwork else { return nil }
        return artwork.scaled(theme.artworkIntensity).darkened(toMaxLuminance: theme.maxBackgroundLuminance).color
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
                    // tint as a layer where there's no system glass.
                    shape.fill(Color.black.opacity(theme.glassDimming))
                    if !fullGlass, let tint { shape.fill(tint) }
                }
                // Clear ↔ Tinted: fading the frosted glass lets what's behind show through sharply.
                .opacity(theme.glassLayerOpacity)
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


/// The theme's shadow drawn only outside the shape (a see-through surface would show it inside).
private struct OuterShadow: View {
    let shape: NotchShape
    let theme: Theme

    var body: some View {
        shape
            .fill(Color.black)
            .shadow(color: theme.shadowColor.opacity(theme.shadowOpacity), radius: theme.shadowRadius, y: theme.shadowYOffset)
            .mask {
                Rectangle()
                    .overlay { shape.fill(Color.black).blendMode(.destinationOut) }
                    .compositingGroup()
            }
    }
}
