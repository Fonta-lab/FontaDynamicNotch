import Foundation
import Observation

/// The look chosen in Settings › Appearance, saved as a theme file (themes/<id>.json). Since v0.7 there's
/// no theme list: the theme that was selected is the one being edited, and any others stay on disk.
/// Changes apply live to every notch.
@MainActor @Observable
final class ThemeStore {
    static let shared = ThemeStore()

    private(set) var userThemes: [Theme] = []
    /// Edited versions of the built-in themes, by id.
    private(set) var builtInEdits: [String: Theme] = [:]
    @ObservationIgnored private var saveTasks: [String: Task<Void, Never>] = [:]

    private init() {}

    nonisolated static var folder: URL { JSONFile.folder.appendingPathComponent("themes", isDirectory: true) }

    /// Built-in themes with the user's edits applied.
    var builtIns: [Theme] { Theme.builtIns.map { builtInEdits[$0.id] ?? $0 } }

    var all: [Theme] { builtIns + userThemes }

    /// The theme the notch uses right now.
    var current: Theme {
        let id = SettingsStore.shared.settings.selectedThemeID
        return builtIns.first { $0.id == id } ?? userThemes.first { $0.id == id } ?? builtIns[0]
    }

    func load() async {
        let (themes, upgraded) = await Task.detached(priority: .userInitiated) { () -> ([Theme], [Theme]) in
            let fm = FileManager.default
            guard let files = try? fm.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil) else { return ([], []) }
            var upgraded: [Theme] = []
            let themes = files.filter { $0.pathExtension == "json" }.compactMap { url -> Theme? in
                guard let data = try? Data(contentsOf: url),
                      var theme = try? JSONDecoder().decode(Theme.self, from: data) else { return nil }
                if Self.upgradeEditedDefaultToV06(&theme, data: data) {
                    // Keep the old file, so the v0.5 look can be brought back by hand.
                    try? data.write(to: url.deletingPathExtension().appendingPathExtension("v0.5-backup.json.bak"))
                    upgraded.append(theme)
                }
                return theme
            }
            return (themes, upgraded)
        }.value
        upgraded.forEach(save)
        builtInEdits = Dictionary(themes.filter(\.isBuiltIn).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        userThemes = themes.filter { !$0.isBuiltIn }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// v0.6 redesigned the Liquid Glass look (light glass like Control Center, glass buttons, no shade).
    /// An edited Default theme saved before v0.6 (no `glassShade` key) gets the new look once;
    /// its colours, sizes, corners and other choices stay as they were. User themes are never changed.
    nonisolated private static func upgradeEditedDefaultToV06(_ theme: inout Theme, data: Data) -> Bool {
        guard theme.id == Theme.defaultID, theme.isGlass,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["glassShade"] == nil else { return false }
        let v06 = Theme.default
        theme.glassButtons = v06.glassButtons
        theme.floatingWidgets = v06.floatingWidgets
        theme.glassShade = v06.glassShade
        theme.glassVariant = v06.glassVariant
        theme.glassDimming = v06.glassDimming
        theme.glassOpacity = v06.glassOpacity
        theme.glassTintIntensity = min(theme.glassTintIntensity, v06.glassTintIntensity)
        return true
    }

    // MARK: Editing

    func update(_ theme: Theme) {
        if theme.isBuiltIn {
            guard builtIns.first(where: { $0.id == theme.id }) != theme else { return }
            builtInEdits[theme.id] = theme
            save(theme)
            return
        }
        guard let i = userThemes.firstIndex(where: { $0.id == theme.id }) else { return }
        guard userThemes[i] != theme else { return }
        userThemes[i] = theme
        save(theme)
    }

    /// "Reset all settings": back to the original look. The edited theme is set aside, not deleted.
    func resetLook() {
        let id = Theme.defaultID
        saveTasks[id]?.cancel()
        guard builtInEdits.removeValue(forKey: id) != nil else { return }
        let url = Self.folder.appendingPathComponent("\(id).json")
        let aside = Self.folder.appendingPathComponent("\(id).before-reset.json.bak")
        Task.detached(priority: .utility) {
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: url, to: aside)
        }
    }

    // MARK: Private

    /// Debounced per theme (sliders change values many times a second).
    private func save(_ theme: Theme) {
        saveTasks[theme.id]?.cancel()
        saveTasks[theme.id] = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            let url = Self.folder.appendingPathComponent("\(theme.id).json")
            await Task.detached(priority: .utility) {
                let enc = JSONEncoder()
                enc.outputFormatting = [.prettyPrinted, .sortedKeys]
                guard let data = try? enc.encode(theme) else { return }
                try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                try? data.write(to: url, options: .atomic)
            }.value
        }
    }
}
