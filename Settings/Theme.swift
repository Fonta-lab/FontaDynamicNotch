import SwiftUI
import AppKit

/// An sRGB colour that can be saved in JSON.
struct CodableColor: Codable, Equatable, Sendable {
    var r: Double, g: Double, b: Double, a: Double = 1

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    /// From a colour picked in a ColorPicker.
    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .white
        self.init(r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent), a: Double(ns.alphaComponent))
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        r = (try? c.decode(Double.self, forKey: .r)) ?? 1
        g = (try? c.decode(Double.self, forKey: .g)) ?? 1
        b = (try? c.decode(Double.self, forKey: .b)) ?? 1
        a = (try? c.decode(Double.self, forKey: .a)) ?? 1
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    static func white(_ a: Double = 1) -> CodableColor { CodableColor(r: 1, g: 1, b: 1, a: a) }
    static let black = CodableColor(r: 0, g: 0, b: 0)
}

enum KnobShape: String, Codable, CaseIterable, Sendable { case circle, capsule, none }
enum SliderFillStyle: String, Codable, CaseIterable, Sendable { case solid, artwork }
/// What the notch is made of: the classic opaque fill, or Liquid Glass (macOS 26; a blurred material before).
enum SurfaceStyle: String, Codable, CaseIterable, Sendable { case solid, liquidGlass }
/// Liquid Glass variant, named like Apple's. (In a floating panel `clear` blurs more than `regular`.)
/// The saved words are swapped on purpose: up to v0.7's first builds the two names were the wrong way
/// round, and this way every saved theme keeps the glass it had.
enum GlassVariant: String, Codable, CaseIterable, Sendable {
    case regular = "clear"
    case clear = "regular"
}
/// Light or dark glass, or following the Mac's appearance like Control Center does (v0.6).
enum GlassShade: String, Codable, CaseIterable, Sendable { case automatic, light, dark }
/// Settings › Appearance › Tint (v0.7).
enum TintMode: String, CaseIterable, Sendable { case clear, solid, artwork }

/// A visual theme (SPEC §10.2). "Default" is built in and read-only; user themes are saved as
/// themes/<id>.json. Every key decodes with a default, so old or hand-edited files still load.
struct Theme: Codable, Equatable, Identifiable, Sendable {
    static let defaultID = "default"

    var id: String = Theme.defaultID
    var name: String = "Default"

    // Colours
    var fallbackBackgroundColor = CodableColor.black
    var primaryTextColor = CodableColor.white()
    var secondaryTextColor = CodableColor.white(0.6)
    var accentColor = CodableColor.white()
    var iconTint = CodableColor.white()
    var sliderTrackColor = CodableColor.white(0.2)
    var sliderFillColor = CodableColor.white()
    var sliderKnobColor = CodableColor.white()
    var useArtworkColor = true
    var artworkIntensity: Double = 1.0
    /// Brightest the artwork background may get (relative luminance). 0.183 keeps white text at 4.5:1.
    var maxBackgroundLuminance: Double = 0.183

    // Corner rounding
    var topFilletRadius: CGFloat = 12
    /// Only read, from themes made before v0.7 (see `openCornerRadius`).
    var openBottomRadius: CGFloat = 24
    /// Bottom corners of the open Classic notch (v0.7).
    var openCornerRadius: CGFloat = 26
    var closedBottomRadius: CGFloat = 10
    var coverRadiusOpen: CGFloat = 12
    var coverRadiusClosed: CGFloat = 5
    var buttonRadius: CGFloat = 8

    // Shadow (open state only)
    var shadowEnabled = true
    var shadowTint = CodableColor.black
    var shadowOpacity: Double = 0.35
    var shadowRadius: CGFloat = 12
    var shadowYOffset: CGFloat = 4

    // Icon sizes
    var topBarIconSize: CGFloat = 12
    var controlIconSize: CGFloat = 16

    // Sliders
    var sliderHeight: CGFloat = 4
    var knobSize: CGFloat = 10
    var knobShape: KnobShape = .circle
    var knobOnlyOnHover = true
    /// A soft shadow under slider knobs (v0.4; the key name is from an earlier shaded version). Off = none.
    var knob3D = true
    var sliderFillStyle: SliderFillStyle = .solid

    // Surface (Liquid Glass). `solid` keeps every existing theme exactly as it was.
    var surfaceStyle: SurfaceStyle = .solid
    var glassVariant: GlassVariant = .clear
    /// false = no tint (the artwork colour can still tint the glass, see `useArtworkColor`).
    var glassTintEnabled = false
    var glassTintColor = Theme.firstTintColor
    /// 0…1. Also the strength of the artwork-colour tint.
    var glassTintIntensity: Double = 0.35
    /// How solid the glass is, like macOS's Clear ↔ Tinted slider: 0 = almost fully see-through, 1 = full glass.
    var glassOpacity: Double = 0.5
    /// Black layer between the glass and the content, for legibility over bright backgrounds.
    var glassDimming: Double = 0.1
    /// Glass in the closed state too. Off: closed stays black like the physical notch.
    var glassWhenClosed = false
    /// Panels and filled buttons inside the open notch are glass too (like Control Center), v0.6.
    /// Off keeps the soft flat highlights.
    var glassButtons = false
    /// With "Control Center style": the open notch has no background panel, only its glass widgets
    /// floating under the notch (v0.6).
    var floatingWidgets = false
    var glassShade: GlassShade = .dark

    /// The built-in Default theme. Since v0.3 these are the user's own settings (Liquid Glass),
    /// updated to the user's v0.6 settings.
    /// `Theme()` keeps the original v0.2 values: they're the fallback for keys missing from a theme
    /// file, so older or imported themes still load exactly as they were made (solid, black).
    static let `default`: Theme = {
        var t = Theme()
        t.topFilletRadius = 1
        t.openBottomRadius = 5
        t.closedBottomRadius = 12
        t.coverRadiusOpen = 13
        t.coverRadiusClosed = 4
        t.shadowRadius = 4
        t.maxBackgroundLuminance = 0.205
        t.sliderFillStyle = .artwork
        t.topBarIconSize = 15
        t.controlIconSize = 16
        t.sliderHeight = 5
        t.knobSize = 11
        t.knobShape = .capsule
        t.knobOnlyOnHover = false
        t.sliderTrackColor = CodableColor(r: 0.57, g: 0.57, b: 0.57)
        t.surfaceStyle = .liquidGlass
        t.glassVariant = .regular
        t.glassOpacity = 1
        t.glassDimming = 0
        t.glassButtons = true
        t.floatingWidgets = true
        t.glassShade = .automatic
        t.glassTintEnabled = false
        t.glassTintIntensity = 0.25
        t.glassWhenClosed = true
        return t
    }()

    var isBuiltIn: Bool { Theme.builtInIDs.contains(id) }

    /// The tint colour until the user picks one: a blue that's easy to see.
    static let firstTintColor = CodableColor(r: 0.04, g: 0.36, b: 0.85)
    /// The unused near-black tint colour of Default before v0.7. It would look like no tint at all.
    private static let oldTintColor = CodableColor(r: 0.02, g: 0.008, b: 0.004)

    /// The three-way tint of v0.7, on top of the two older switches (so nothing needs converting).
    var tintMode: TintMode {
        get { useArtworkColor ? .artwork : glassTintEnabled ? .solid : .clear }
        set {
            useArtworkColor = newValue == .artwork
            glassTintEnabled = newValue == .solid
        }
    }

    /// Solid and Liquid Glass each remember their own tint intensity.
    func tintIntensity(glass: Bool) -> Double { glass ? glassTintIntensity : artworkIntensity }
    mutating func setTintIntensity(_ v: Double, glass: Bool) {
        if glass { glassTintIntensity = v } else { artworkIntensity = v }
    }

    /// The values that aren't in Settings any more (v0.7), the same for everyone. What theme files say
    /// about them is kept on disk but not used.
    func withFixedValues() -> Theme {
        var t = self
        let d = Theme.default
        t.fallbackBackgroundColor = d.fallbackBackgroundColor
        t.primaryTextColor = d.primaryTextColor
        t.secondaryTextColor = d.secondaryTextColor
        t.accentColor = d.accentColor
        t.iconTint = d.iconTint
        t.sliderTrackColor = d.sliderTrackColor
        t.sliderFillColor = d.sliderFillColor
        t.sliderKnobColor = d.sliderKnobColor
        t.maxBackgroundLuminance = d.maxBackgroundLuminance
        t.glassShade = d.glassShade
        t.glassDimming = d.glassDimming
        t.glassWhenClosed = d.glassWhenClosed
        return t
    }

    // Convenience colours for views
    var fallbackBackground: Color { fallbackBackgroundColor.color }
    var primaryText: Color { primaryTextColor.color }
    var secondaryText: Color { secondaryTextColor.color }
    var accent: Color { accentColor.color }
    var iconColor: Color { iconTint.color }
    var sliderTrack: Color { sliderTrackColor.color }
    var sliderFill: Color { sliderFillColor.color }
    var sliderKnob: Color { sliderKnobColor.color }
    var shadowColor: Color { shadowTint.color }

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Theme()
        func v<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        id = v(.id, UUID().uuidString)
        name = v(.name, "Imported theme")
        fallbackBackgroundColor = v(.fallbackBackgroundColor, d.fallbackBackgroundColor)
        primaryTextColor = v(.primaryTextColor, d.primaryTextColor)
        secondaryTextColor = v(.secondaryTextColor, d.secondaryTextColor)
        accentColor = v(.accentColor, d.accentColor)
        iconTint = v(.iconTint, d.iconTint)
        sliderTrackColor = v(.sliderTrackColor, d.sliderTrackColor)
        sliderFillColor = v(.sliderFillColor, d.sliderFillColor)
        sliderKnobColor = v(.sliderKnobColor, d.sliderKnobColor)
        useArtworkColor = v(.useArtworkColor, d.useArtworkColor)
        artworkIntensity = v(.artworkIntensity, d.artworkIntensity)
        maxBackgroundLuminance = v(.maxBackgroundLuminance, d.maxBackgroundLuminance)
        topFilletRadius = v(.topFilletRadius, d.topFilletRadius)
        openBottomRadius = v(.openBottomRadius, d.openBottomRadius)
        // 5 was the default while there was no slider for it: nearly square. Other values were chosen.
        openCornerRadius = v(.openCornerRadius, openBottomRadius == 5 ? d.openCornerRadius : openBottomRadius)
        closedBottomRadius = v(.closedBottomRadius, d.closedBottomRadius)
        coverRadiusOpen = v(.coverRadiusOpen, d.coverRadiusOpen)
        coverRadiusClosed = v(.coverRadiusClosed, d.coverRadiusClosed)
        buttonRadius = v(.buttonRadius, d.buttonRadius)
        shadowEnabled = v(.shadowEnabled, d.shadowEnabled)
        shadowTint = v(.shadowTint, d.shadowTint)
        shadowOpacity = v(.shadowOpacity, d.shadowOpacity)
        shadowRadius = v(.shadowRadius, d.shadowRadius)
        shadowYOffset = v(.shadowYOffset, d.shadowYOffset)
        topBarIconSize = v(.topBarIconSize, d.topBarIconSize)
        controlIconSize = v(.controlIconSize, d.controlIconSize)
        sliderHeight = v(.sliderHeight, d.sliderHeight)
        knobSize = v(.knobSize, d.knobSize)
        knobShape = v(.knobShape, d.knobShape)
        knobOnlyOnHover = v(.knobOnlyOnHover, d.knobOnlyOnHover)
        knob3D = v(.knob3D, d.knob3D)
        sliderFillStyle = v(.sliderFillStyle, d.sliderFillStyle)
        surfaceStyle = v(.surfaceStyle, d.surfaceStyle)
        glassVariant = v(.glassVariant, d.glassVariant)
        glassTintEnabled = v(.glassTintEnabled, d.glassTintEnabled)
        glassTintColor = v(.glassTintColor, d.glassTintColor)
        if !glassTintEnabled, glassTintColor == Theme.oldTintColor { glassTintColor = Theme.firstTintColor }
        glassTintIntensity = v(.glassTintIntensity, d.glassTintIntensity)
        glassDimming = v(.glassDimming, d.glassDimming)
        glassOpacity = v(.glassOpacity, d.glassOpacity)
        glassWhenClosed = v(.glassWhenClosed, d.glassWhenClosed)
        glassButtons = v(.glassButtons, d.glassButtons)
        floatingWidgets = v(.floatingWidgets, d.floatingWidgets)
        glassShade = v(.glassShade, d.glassShade)
    }
}
