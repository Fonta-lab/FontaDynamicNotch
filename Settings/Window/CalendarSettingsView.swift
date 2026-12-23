import SwiftUI

/// Settings › Calendar (SPEC §10.7).
struct CalendarSettingsView: View {
    @Bindable private var store = SettingsStore.shared
    private var calendar: CalendarStore { .shared }

    var body: some View {
        Form {
            Section {
                Toggle("Show calendar", isOn: Binding(
                    get: { store.settings.showsCalendar },
                    set: { on in
                        store.settings.showsCalendar = on
                        if on { calendar.requestAccess() }   // macOS asks only the first time
                    }))
                    .disabled(isOnlyWidget)
            } footer: {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Hide completed reminders", isOn: $store.settings.hideCompletedReminders)
                Toggle("Hide all-day events", isOn: $store.settings.hideAllDayEvents)
                Toggle("Auto-scroll to next event", isOn: $store.settings.scrollToNextEvent)
                Toggle("Always show full event titles", isOn: $store.settings.showFullEventTitles)
            }
            Section("Calendars") {
                if calendar.eventAccess == .allowed {
                    rows(calendar.calendars, empty: "No calendars")
                } else {
                    missingAccess(calendar.eventAccess, "your calendars", reminders: false)
                }
            }
            Section("Reminders") {
                if calendar.reminderAccess == .allowed {
                    rows(calendar.reminderLists, empty: "No reminder lists")
                } else {
                    missingAccess(calendar.reminderAccess, "your reminders", reminders: true)
                }
            }
        }
        .task(id: [calendar.revision, calendar.eventAccess == .allowed ? 1 : 0, calendar.reminderAccess == .allowed ? 1 : 0]) {
            await calendar.loadLists()
        }
        // Back from System Settings, where the permission may have changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            calendar.readAccess()
        }
    }

    private var isOnlyWidget: Bool {
        store.settings.appStyle == .widget && store.settings.visibleWidgets == [.calendar]
    }

    private var note: String {
        if isOnlyWidget { return "The calendar is the only widget showing, so it can't be switched off." }
        return store.settings.appStyle == .widget
            ? "For the Widget style: the same switch as in Appearance."
            : "For the Classic style: the open notch gets wider to make room."
    }

    @ViewBuilder private func rows(_ lists: [CalendarList], empty: String) -> some View {
        if lists.isEmpty { Text(empty).foregroundStyle(.secondary) }
        ForEach(lists) { list in
            Toggle(isOn: Binding(
                get: { !store.settings.hiddenCalendars.contains(list.id) },
                set: { on in
                    store.settings.hiddenCalendars.removeAll { $0 == list.id }
                    if !on { store.settings.hiddenCalendars.append(list.id) }
                })) {
                HStack(spacing: Spacing.s) {
                    Circle().fill(list.color.color).frame(width: 10, height: 10)
                    Text(list.title)
                    if !list.account.isEmpty { Text(list.account).font(.caption).foregroundStyle(.secondary) }
                }
            }
            .tint(list.color.color)
        }
    }

    private func missingAccess(_ access: CalendarStore.Access, _ what: String, reminders: Bool) -> some View {
        HStack {
            Text(access == .notAsked ? "The app hasn't asked for \(what) yet." : "The app isn't allowed to see \(what).")
                .foregroundStyle(.secondary)
            Spacer()
            if access == .notAsked {
                Button("Allow access…") { calendar.requestAccess() }
            } else {
                Button("Open System Settings…") { calendar.openPrivacySettings(reminders: reminders) }
            }
        }
    }
}
