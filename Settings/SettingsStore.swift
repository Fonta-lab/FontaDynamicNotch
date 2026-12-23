import Foundation
import Observation

/// Holds the live settings. Loads and saves `settings.json` off the main thread (debounced 0.5 s).
@MainActor @Observable
final class SettingsStore {
    static let shared = SettingsStore()

    var settings = AppSettings() {
        didSet { if settings != oldValue { scheduleSave() } }
    }

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var loaded = false
    /// True if the saved data is from before v0.7, or there is none: the style isn't chosen yet.
    @ObservationIgnored private var styleUndecided = false
    @ObservationIgnored private var isExistingUser = false

    nonisolated static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FontaDynamicNotch", isDirectory: true)
    }
    nonisolated private static var fileURL: URL { folder.appendingPathComponent("settings.json") }

    private init() {}

    /// Reads settings.json on a background thread, then applies it.
    func load() async {
        let loadedSettings = await Task.detached(priority: .userInitiated) { () -> LoadResult in
            let data = try? Data(contentsOf: Self.fileURL)
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let settings = data.flatMap { try? JSONDecoder().decode(AppSettings.self, from: $0) }
            let hasState = FileManager.default.fileExists(atPath: Self.folder.appendingPathComponent("state.json").path)
            return LoadResult(settings: settings ?? AppSettings(), hasStyle: json?["appStyle"] != nil,
                              existing: data != nil || hasState)
        }.value
        loaded = true
        styleUndecided = !loadedSettings.hasStyle
        isExistingUser = loadedSettings.existing
        settings = loadedSettings.settings
    }

    private struct LoadResult: Sendable {
        let settings: AppSettings
        let hasStyle: Bool
        let existing: Bool
    }

    /// First launch of v0.7 (runs once: afterwards the style is saved). People whose notch showed
    /// floating widgets keep them (Widget); everyone else, and new installs, get Classic with the
    /// theme's own Solid or Liquid Glass. Call after the themes are loaded.
    func convertStyleIfNeeded(theme: Theme) {
        guard loaded, styleUndecided else { return }
        styleUndecided = false
        settings.appStyle = isExistingUser && theme.showedFloatingWidgetsInV06 ? .widget : .classic
        if settings.appStyle == .widget {
            // v0.6's widgets were always this glass, whatever the theme said; now they follow it.
            var t = theme
            t.glassVariant = .regular
            t.glassOpacity = 1
            ThemeStore.shared.update(t)
        }
        saveTask?.cancel()
        let snapshot = settings
        saveTask = Task.detached(priority: .utility) { Self.write(snapshot) }
    }

    private func scheduleSave() {
        guard loaded else { return }
        saveTask?.cancel()
        let snapshot = settings
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await Task.detached(priority: .utility) { Self.write(snapshot) }.value
        }
    }

    /// Writes immediately (used on quit).
    func flush() {
        guard loaded else { return }
        saveTask?.cancel()
        Self.write(settings)
    }

    nonisolated private static func write(_ s: AppSettings) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(s) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
