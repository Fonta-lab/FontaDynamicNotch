import Foundation

/// A button in the open notch's top bar (SPEC §10.3).
enum TopModule: String, Codable, CaseIterable, Identifiable, Sendable {
    case homeFiles, screenBrightness, keyboardBrightness, battery, openSettings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .homeFiles: "Home / Files"
        case .screenBrightness: "Screen brightness"
        case .keyboardBrightness: "Keyboard brightness"
        case .battery: "Battery"
        case .openSettings: "Open Settings"
        }
    }

    var symbol: String {
        switch self {
        case .homeFiles: "house.fill"
        case .screenBrightness: "sun.max.fill"
        case .keyboardBrightness: "light.max"
        case .battery: "battery.75percent"
        case .openSettings: "gearshape.fill"
        }
    }

    static let defaultLeft: [TopModule] = [.homeFiles, .screenBrightness, .keyboardBrightness]
    static let defaultRight: [TopModule] = [.battery, .openSettings]
}

/// Where the music comes from (v0.7). Only Spotify works until the other two are built.
enum MediaSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case spotify, appleMusic, nowPlaying
    var id: String { rawValue }
    var title: String {
        switch self {
        case .spotify: "Spotify"
        case .appleMusic: "Apple Music"
        case .nowPlaying: "Now Playing"
        }
    }
    var isAvailable: Bool { self == .spotify }
}

/// Which alarm sound plays: a macOS sound or one the user imported (copied into sounds/).
struct AlarmSoundRef: Codable, Equatable, Hashable, Sendable {
    var isCustom = false
    var fileName = "Glass.aiff"

    var displayName: String { (fileName as NSString).deletingPathExtension }

    var url: URL {
        isCustom ? JSONFile.folder.appendingPathComponent("sounds").appendingPathComponent(fileName)
                 : URL(fileURLWithPath: "/System/Library/Sounds").appendingPathComponent(fileName)
    }

    init(isCustom: Bool = false, fileName: String = "Glass.aiff") {
        self.isCustom = isCustom
        self.fileName = fileName
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isCustom = (try? c.decode(Bool.self, forKey: .isCustom)) ?? false
        fileName = (try? c.decode(String.self, forKey: .fileName)) ?? "Glass.aiff"
    }
}

/// All user settings. Every key decodes on its own with a default, so adding settings later — or a
/// bad value in one key — never wipes the rest of the file.
struct AppSettings: Codable, Equatable, Sendable {
    var schemaVersion = 1
    // General
    var notchOnAllScreens = true
    var showFakeNotchWhenIdle = true
    var showMenuBarIcon = true
    var hoverOpenDelay: Double = 0.08
    var closeDelay: Double = 0
    var pausedMusicVisibleMinutes: Double = 10
    // Appearance
    /// New installs start with Classic; see SettingsStore.convertStyleIfNeeded for older ones.
    var appStyle = AppStyle.classic
    var selectedThemeID = Theme.defaultID
    // Music
    var mediaSource = MediaSource.spotify
    var musicBarCount = 5
    var musicBarSpeed: Double = 0.63
    var musicBarsUseArtworkColor = true
    // Calendar
    var hideCompletedReminders = true
    var hideAllDayEvents = false
    var scrollToNextEvent = true
    var showFullEventTitles = false
    /// Calendars and reminder lists switched off, by EventKit identifier. New ones start on.
    var hiddenCalendars: [String] = []
    // Timers
    var alarmSound = AlarmSoundRef()
    var alarmVolume: Double = 1.0
    // Animations
    var animations = AnimationSettings()
    var springEditorAdvanced = false
    // Layout & modules
    var leftModules = TopModule.defaultLeft
    var rightModules = TopModule.defaultRight
    var hiddenModules: [TopModule] = [.battery]
    /// Only read, from settings made before v0.7 (see `classicWidth`).
    var openWidth: Double = 640
    /// Classic's open width, without the calendar (v0.7).
    var classicWidth = Double(WidgetMetrics.classicWidth)
    var openHeight: Double = 176
    /// Classic's optional calendar block (in Widget it's one of the widgets).
    var classicCalendar = false
    // Widget style
    var widgetOrder = NotchWidget.allCases
    var hiddenWidgets: [NotchWidget] = []
    var widgetScale: Double = 1
    var closedWingWidth: Double = 39
    /// Extra height for the closed shape, because the physical notch hangs a bit below what macOS reports.
    var closedHeightExtra: Double = 0
    // Advanced
    var showDebugOverlay = false

    init() {}

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        func v<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        // Names from other versions (like the counter, removed in v0.7) are skipped one by one, so
        // they don't throw away the rest of the list.
        func list<T: RawRepresentable>(_ key: CodingKeys, _ fallback: [T]) -> [T] where T.RawValue == String {
            (try? c.decode([String].self, forKey: key))?.compactMap(T.init(rawValue:)) ?? fallback
        }
        schemaVersion = v(.schemaVersion, d.schemaVersion)
        notchOnAllScreens = v(.notchOnAllScreens, d.notchOnAllScreens)
        showFakeNotchWhenIdle = v(.showFakeNotchWhenIdle, d.showFakeNotchWhenIdle)
        showMenuBarIcon = v(.showMenuBarIcon, d.showMenuBarIcon)
        hoverOpenDelay = v(.hoverOpenDelay, d.hoverOpenDelay)
        closeDelay = v(.closeDelay, d.closeDelay)
        pausedMusicVisibleMinutes = v(.pausedMusicVisibleMinutes, d.pausedMusicVisibleMinutes)
        appStyle = v(.appStyle, d.appStyle)
        selectedThemeID = v(.selectedThemeID, d.selectedThemeID)
        musicBarCount = v(.musicBarCount, d.musicBarCount)
        musicBarSpeed = v(.musicBarSpeed, d.musicBarSpeed)
        musicBarsUseArtworkColor = v(.musicBarsUseArtworkColor, d.musicBarsUseArtworkColor)
        mediaSource = v(.mediaSource, d.mediaSource)
        hideCompletedReminders = v(.hideCompletedReminders, d.hideCompletedReminders)
        hideAllDayEvents = v(.hideAllDayEvents, d.hideAllDayEvents)
        scrollToNextEvent = v(.scrollToNextEvent, d.scrollToNextEvent)
        showFullEventTitles = v(.showFullEventTitles, d.showFullEventTitles)
        hiddenCalendars = v(.hiddenCalendars, d.hiddenCalendars)
        alarmSound = v(.alarmSound, d.alarmSound)
        alarmVolume = v(.alarmVolume, d.alarmVolume)
        animations = v(.animations, d.animations)
        springEditorAdvanced = v(.springEditorAdvanced, d.springEditorAdvanced)
        leftModules = Self.cleaned(list(.leftModules, d.leftModules), allowed: TopModule.defaultLeft)
        rightModules = Self.cleaned(list(.rightModules, d.rightModules), allowed: TopModule.defaultRight)
        hiddenModules = list(.hiddenModules, d.hiddenModules)
        // Settings from before v0.7 don't know the battery: it starts off for them too.
        let knowsBattery = (try? c.decode([String].self, forKey: .rightModules))?.contains(TopModule.battery.rawValue) ?? false
        if !knowsBattery, !hiddenModules.contains(.battery) { hiddenModules.append(.battery) }
        openWidth = v(.openWidth, d.openWidth)
        // 640 was the default and made the player very wide; a width the user picked is kept.
        classicWidth = v(.classicWidth, openWidth == d.openWidth ? d.classicWidth : openWidth)
        openHeight = v(.openHeight, d.openHeight)
        classicCalendar = v(.classicCalendar, d.classicCalendar)
        widgetOrder = Self.cleaned(list(.widgetOrder, d.widgetOrder), allowed: NotchWidget.allCases)
        hiddenWidgets = list(.hiddenWidgets, d.hiddenWidgets)
        widgetScale = v(.widgetScale, d.widgetScale)
        closedWingWidth = v(.closedWingWidth, d.closedWingWidth)
        closedHeightExtra = v(.closedHeightExtra, d.closedHeightExtra)
        showDebugOverlay = v(.showDebugOverlay, d.showDebugOverlay)
    }

    /// Keeps a saved order valid: no duplicates, nothing from the other group, nothing missing.
    private static func cleaned<T: Hashable>(_ list: [T], allowed: [T]) -> [T] {
        var seen = Set<T>()
        let kept = list.filter { allowed.contains($0) && seen.insert($0).inserted }
        return kept + allowed.filter { !seen.contains($0) }
    }

    func isVisible(_ m: TopModule) -> Bool { !hiddenModules.contains(m) }

    /// The widgets to show, in the user's order. At least one always shows.
    var visibleWidgets: [NotchWidget] {
        let shown = widgetOrder.filter { !hiddenWidgets.contains($0) }
        return shown.isEmpty ? [widgetOrder.first ?? .media] : shown
    }

    /// The calendar switch of the current style. In Widget it can't be turned off while it's the only one.
    var showsCalendar: Bool {
        get { appStyle == .classic ? classicCalendar : visibleWidgets.contains(.calendar) }
        set {
            if appStyle == .classic { classicCalendar = newValue; return }
            setWidget(.calendar, visible: newValue)
        }
    }

    /// Switches a widget on or off; the last one stays on.
    mutating func setWidget(_ widget: NotchWidget, visible: Bool) {
        guard visible || visibleWidgets != [widget] else { return }
        // If the list had hidden all of them, one was showing anyway: write down what's really shown.
        let shown = visibleWidgets
        hiddenWidgets = widgetOrder.filter { $0 == widget ? !visible : !shown.contains($0) }
    }

    /// Puts the visible widgets in this order; hidden ones keep their place.
    mutating func reorderVisibleWidgets(_ order: [NotchWidget]) {
        var next = order.makeIterator()
        let shown = Set(visibleWidgets)
        guard Set(order) == shown else { return }
        widgetOrder = widgetOrder.map { shown.contains($0) ? next.next() ?? $0 : $0 }
    }

    /// Whether the calendar shows this item, by the options in Settings › Calendar. (Completed
    /// reminders are decided by the list, which keeps the ones just ticked.)
    func shows(_ item: CalendarItem) -> Bool {
        !(hideAllDayEvents && item.isAllDay && item.kind == .event) && !hiddenCalendars.contains(item.listID)
    }
}
