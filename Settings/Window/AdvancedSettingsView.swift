import SwiftUI

/// Settings › Advanced (SPEC §10.8): opening and closing, feature report, debug overlay, fine-tune, reset, data folder.
struct AdvancedSettingsView: View {
    @Bindable private var store = SettingsStore.shared
    private var brightness: BrightnessService { .shared }
    private var calendar: CalendarStore { .shared }
    @State private var control: SystemStatus.ControlPermission = .unknown
    private var music: MusicPlayer { MusicHub.shared.current }
    @State private var notifications: Bool?
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section("Opening and closing") {
                LabeledSlider(title: "Hover delay before opening", value: $store.settings.hoverOpenDelay,
                              range: 0...0.6, format: { String(format: "%.2f s", $0) })
                LabeledSlider(title: "Delay before closing", value: $store.settings.closeDelay,
                              range: 0...1, format: { String(format: "%.2f s", $0) })
            }
            Section("Feature availability on this Mac") {
                row("Screen brightness control", ok: brightness.screenAvailable)
                row("Keyboard brightness control", ok: brightness.keyboardAvailable)
                if let player = music as? ScriptedPlayer {
                    row("\(store.settings.mediaSource.title) control", ok: control == .allowed ? true : control == .denied ? false : nil,
                        detail: control == .notRunning ? "Open \(player.app.name) to check" : control == .notAsked ? "Not asked yet" : nil)
                } else {
                    row("Now Playing", ok: music.notice == nil)
                }
                access("Calendar access", calendar.eventAccess)
                access("Reminders access", calendar.reminderAccess)
                HStack {
                    row("Notifications", ok: notifications, detail: notifications == nil ? "Not asked yet" : nil)
                    if notifications != true {
                        Button("Ask") { Task { _ = await SystemStatus.requestNotifications(); await refresh() } }
                    }
                }
            }
            Section("Debug") {
                Toggle("Show geometry overlay", isOn: $store.settings.showDebugOverlay)
                Stepper(value: $store.settings.closedHeightExtra, in: 0...10, step: 1) {
                    LabeledContent("Closed notch extra height", value: "\(Int(store.settings.closedHeightExtra)) pt")
                }
            }
            Section("Data") {
                Button("Open data folder") {
                    let url = JSONFile.folder
                    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(url)
                }
                Button("Reset all settings…", role: .destructive) { confirmReset = true }
                Text("Resets every setting to its default. Your timers and imported sounds are kept.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .task { await refresh() }
        .confirmationDialog("Reset all settings to their defaults?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) {
                store.settings = AppSettings()
                ThemeStore.shared.resetLook()
            }
        }
    }

    private func refresh() async {
        calendar.readAccess()
        if let player = music as? ScriptedPlayer { control = await SystemStatus.permission(toControl: player.app) }
        notifications = await SystemStatus.notificationsAllowed()
    }

    private func access(_ title: String, _ access: CalendarStore.Access) -> some View {
        row(title, ok: access == .allowed ? true : access == .denied ? false : nil, detail: "Not asked yet")
    }

    private func row(_ title: String, ok: Bool?, detail: String? = nil) -> some View {
        LabeledContent(title) {
            switch ok {
            case true?: Label("Available", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case false?: Label("Not available", systemImage: "xmark.circle.fill").foregroundStyle(.red)
            case nil: Label(detail ?? "Unknown", systemImage: "questionmark.circle").foregroundStyle(.secondary)
            }
        }
    }
}
