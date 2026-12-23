import AppKit
import EventKit
import Observation

/// Events and reminders for the 21 days of the calendar. Reads them only while a calendar is on
/// screen; a change made meanwhile (EventKit's notification, a new day) just marks them as old.
@MainActor @Observable
final class CalendarStore {
    static let shared = CalendarStore()

    enum Access: Sendable { case notAsked, allowed, denied }

    private(set) var eventAccess = Access.notAsked
    private(set) var reminderAccess = Access.notAsked
    /// Start of today; changes at midnight.
    private(set) var today = Calendar.current.startOfDay(for: Date())
    private(set) var items: [Date: [CalendarItem]] = [:]
    private(set) var isLoaded = false
    /// For Settings › Calendar.
    private(set) var calendars: [CalendarList] = []
    private(set) var reminderLists: [CalendarList] = []
    /// Goes up when something changed in Calendar or Reminders.
    private(set) var revision = 0

    @ObservationIgnored private let backend = CalendarBackend()
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// How many calendars are on screen (one per open notch).
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var isStale = true
    @ObservationIgnored private var needsFreshStore = false
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    private init() {}

    func items(on day: Date) -> [CalendarItem] { items[day] ?? [] }

    // MARK: Access

    /// Reads the current permissions. Never shows the macOS question.
    func readAccess() {
        let events = Self.access(.event), reminders = Self.access(.reminder)
        guard events != eventAccess || reminders != reminderAccess else { return }
        eventAccess = events
        reminderAccess = reminders
        isStale = true
        needsFreshStore = true
    }

    private static func access(_ type: EKEntityType) -> Access {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: .allowed
        case .notDetermined: .notAsked
        default: .denied   // refused, restricted, or "add only", which can't read
        }
    }

    /// Shows the macOS questions (events, then reminders) the first time; does nothing once answered.
    func requestAccess() {
        Task {
            if Self.access(.event) == .notAsked { await backend.requestEvents() }
            readAccess()
            if Self.access(.reminder) == .notAsked { await backend.requestReminders() }
            readAccess()
            loadIfNeeded()
        }
    }

    // MARK: On screen

    func appeared() {
        viewers += 1
        startObserving()
        updateToday()
        readAccess()
        loadIfNeeded()
    }

    func disappeared() { viewers = max(0, viewers - 1) }

    private func startObserving() {
        guard observers.isEmpty else { return }
        for name in [Notification.Name.EKEventStoreChanged, .NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { CalendarStore.shared.changed() }
            })
        }
    }

    private func changed() {
        isStale = true
        revision += 1
        updateToday()
        loadIfNeeded()
    }

    private func updateToday() {
        let now = Calendar.current.startOfDay(for: Date())
        if now != today { today = now; isStale = true }
    }

    private func loadIfNeeded() {
        guard viewers > 0, isStale, eventAccess == .allowed || reminderAccess == .allowed else { return }
        isStale = false
        let days = (0..<CalendarRange.count).map { CalendarRange.day($0, today: today) }
        let events = eventAccess == .allowed, reminders = reminderAccess == .allowed
        let fresh = needsFreshStore
        needsFreshStore = false
        loadTask?.cancel()
        loadTask = Task {
            let found = await backend.load(days: days, events: events, reminders: reminders, fresh: fresh)
            guard !Task.isCancelled else { return }
            if items != found { items = found }
            isLoaded = true
        }
    }

    /// Reads the calendars and lists for Settings.
    func loadLists() async {
        startObserving()
        readAccess()
        calendars = eventAccess == .allowed ? await backend.lists(reminders: false) : []
        reminderLists = reminderAccess == .allowed ? await backend.lists(reminders: true) : []
    }

    // MARK: Actions

    /// Ticks a reminder off (or back on). It changes at once, and goes back if saving fails.
    func toggle(_ item: CalendarItem) {
        guard item.kind == .reminder else { return }
        let done = !item.isCompleted
        setLocally(item.id, done)
        Task {
            if !(await backend.setCompleted(item.itemID, done)) { setLocally(item.id, !done) }
        }
    }

    private func setLocally(_ id: String, _ done: Bool) {
        for (day, list) in items {
            if let i = list.firstIndex(where: { $0.id == id }) { items[day]?[i].isCompleted = done }
        }
    }

    /// Shows an event in Calendar. The address isn't documented by Apple; if it stops working,
    /// Calendar itself still opens.
    func openInCalendar(_ item: CalendarItem) {
        var path = ""
        if item.isRecurring, let start = item.start {
            // One repeat of an event is found by its start, written in UTC.
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            path = f.string(from: start) + "/"
        }
        let id = item.itemID.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-"))) ?? ""
        if let url = URL(string: "ical://ekevent/\(path)\(id)?method=show&options=more"), NSWorkspace.shared.open(url) { return }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func openPrivacySettings(reminders: Bool = false) {
        let page = reminders ? "Privacy_Reminders" : "Privacy_Calendars"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") {
            NSWorkspace.shared.open(url)
        }
    }
}
