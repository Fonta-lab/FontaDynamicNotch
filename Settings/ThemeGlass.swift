import SwiftUI

/// The built-in theme list and the Liquid Glass helpers.
extension Theme {
    /// Only one built-in theme: Default. Its Surface can be Solid or Liquid Glass.
    static let builtInIDs: Set<String> = [defaultID]
    static let builtIns: [Theme] = [.default]

    var isGlass: Bool { surfaceStyle == .liquidGlass }

    /// The look the glass itself is drawn in, given the Mac's appearance. The content on top stays
    /// in the dark look (white text).
    func glassColorScheme(system: ColorScheme) -> ColorScheme {
        switch glassShade {
        case .automatic: system
        case .light: .light
        case .dark: .dark
        }
    }

    /// Opacity of the whole glass (glass + legibility layer): at the "Clear" end only a faint glass
    /// is left, so what's behind shows through almost unchanged. The bright edge (v0.6) isn't faded.
    var glassLayerOpacity: Double { 0.12 + 0.88 * min(1, max(0, glassOpacity)) }

    /// The colour the glass is tinted with, already at its strength (nil = clear glass).
    /// While music plays and "Use artwork colour" is on, the cover colour wins over the custom tint.
    /// It goes through the same darkening as the solid background, so white text keeps its contrast.
    func glassTint(artwork: RGBColor?) -> Color? {
        if useArtworkColor, let artwork {
            let c = artwork.scaled(artworkIntensity).darkened(toMaxLuminance: maxBackgroundLuminance)
            return c.color.opacity(glassTintIntensity)
        }
        guard glassTintEnabled, glassTintIntensity > 0 else { return nil }
        return glassTintColor.color.opacity(glassTintIntensity * glassTintColor.a)
    }

    @available(macOS 26, *)
    /// The glass itself, with the tint (custom or artwork colour) done by the system so the glass's
    /// edge highlights stay on top of it.
    func glass(tint: Color?) -> Glass {
        // Swapped on purpose: the notch is a floating panel over other apps, and there the system's
        // `.regular` glass is the more see-through of the two (`.clear` comes out heavily frosted),
        // so "Clear" in Settings uses `.regular`. Checked by eye on macOS 27 (v0.3 and again v0.6).
        let base: Glass = glassVariant == .clear ? .regular : .clear
        guard let tint else { return base }
        return base.tint(tint)
    }
}

enum GlassSupport {
    /// True on macOS 26 and later, where the real Liquid Glass is drawn.
    static var isFullGlassAvailable: Bool {
        if #available(macOS 26, *) { return !forceFallback }
        return false
    }

    /// Debug switch to see the macOS 14/15 fallback on a newer Mac:
    /// `defaults write com.fonta.dynamicnotch ForceGlassFallback -bool YES`, then relaunch.
    static let forceFallback = UserDefaults.standard.bool(forKey: "ForceGlassFallback")
}
