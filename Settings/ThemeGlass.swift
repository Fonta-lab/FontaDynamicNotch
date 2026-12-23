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

    /// The tint's colour before its intensity: the picked colour, or the cover's while music is active.
    private func tintSource(artwork: RGBColor?) -> RGBColor? {
        switch tintMode {
        case .clear: nil
        case .solid: RGBColor(r: glassTintColor.r, g: glassTintColor.g, b: glassTintColor.b)
        case .artwork: artwork
        }
    }

    /// The colour the glass is tinted with, already at its strength (nil = clear glass). Darkened when
    /// needed, so white text stays readable.
    func glassTint(artwork: RGBColor?) -> Color? {
        guard glassTintIntensity > 0, let c = tintSource(artwork: artwork) else { return nil }
        // On glass a dark cover's colour would only look like dirt, so it's brightened first.
        let source = tintMode == .artwork ? c.brightenedForGlass : c
        return source.darkened(toMaxLuminance: maxBackgroundLuminance).color.opacity(glassTintIntensity)
    }

    /// The same for the Solid look: the background's colour (nil = black).
    func solidTint(artwork: RGBColor?) -> Color? {
        tintSource(artwork: artwork)?.scaled(artworkIntensity).darkened(toMaxLuminance: maxBackgroundLuminance).color
    }

    /// macOS ignores the tint of `.regular` glass in windows that are never active, like the notch: there
    /// the tint is drawn as a layer on the glass. `.clear` glass keeps its tint (checked on macOS 27).
    var systemTintsGlass: Bool { glassVariant == .clear }

    /// The glass itself. With `systemTintsGlass` the tint is part of it, so the edge highlights stay on top.
    @available(macOS 26, *)
    func glass(tint: Color?) -> Glass {
        guard glassVariant == .clear else { return .regular }
        return tint.map { Glass.clear.tint($0) } ?? .clear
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
