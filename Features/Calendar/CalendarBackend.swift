import AppKit
import EventKit

/// Everything that talks to EventKit's database, off the main thread.
actor CalendarBackend {
    private let store = EKEventStore()

    func requestEvents() async { _ = try? await store.requestFullAccessToEvents() }
    func requestReminders() async { _ = try? await store.requestFullAccessToReminders() }

    /// Events and reminders of the given days, by start of day. `fresh` drops what EventKit remembers
    /// from before access was given.
    func load(days: [Date], events: Bool, reminders: Bool, fresh: Bool) async -> [Date: [CalendarItem]] {
        if fresh { store.reset() }
        guard let first = days.first, let last = days.last,
              let end = Calendar.current.date(byAdding: .day, value: 1, to: last) else { return [:] }
        var result: [Date: [CalendarItem]] = [:]
        if events {
            let found = store.events(matching: store.predicateForEvents(withStart: first, end: end, calendars: nil))
            for event in found where !Self.isDeclined(event) {
                for day in days {
                    if let item = Self.item(event, on: day) { result[day, default: []].append(item) }
                }
            }
        }
        if reminders {
            for item in await loadReminders() {
                guard let due = item.due else { continue }
                let day = Calendar.current.startOfDay(for: due)
                if day >= first, day < end { result[day, default: []].append(item.item) }
            }
        }
        return result.mapValues { $0.sorted(by: CalendarItem.inOrder) }
    }

    /// All calendars or all reminder lists. Its own store, so it always sees the current permission.
    func lists(reminders: Bool) -> [CalendarList] {
        EKEventStore().calendars(for: reminders ? .reminder : .event)
            .map { CalendarList(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "", color: Self.color($0)) }
            .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    /// True if it was saved.
    func setCompleted(_ id: String, _ done: Bool) -> Bool {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        reminder.isCompleted = done
        do { try store.save(reminder, commit: true); return true } catch { return false }
    }

    // MARK: Conversion

    private struct DueItem: Sendable { let due: Date?; let item: CalendarItem }

    private func loadReminders() async -> [DueItem] {
        let predicate = store.predicateForReminders(in: nil)
        return await withCheckedContinuation { done in
            // @Sendable: EventKit answers on its own thread, not on this actor.
            store.fetchReminders(matching: predicate) { @Sendable list in
                done.resume(returning: (list ?? []).compactMap(Self.item))
            }
        }
    }

    private static func item(_ r: EKReminder) -> DueItem? {
        guard let parts = r.dueDateComponents, let due = Calendar.current.date(from: parts) else { return nil }
        let timed = parts.hour != nil
        return DueItem(due: due, item: CalendarItem(
            id: r.calendarItemIdentifier, kind: .reminder, itemID: r.calendarItemIdentifier,
            listID: r.calendar?.calendarIdentifier ?? "",
            title: r.title ?? "Reminder", location: r.location, color: color(r.calendar),
            start: timed ? due : nil, isCompleted: r.isCompleted))
    }

    /// The part of an event that falls on `day`, or nil. An event over several days shows its start
    /// time on the first day, its end time on the last, and "All-day" between.
    private static func item(_ e: EKEvent, on day: Date) -> CalendarItem? {
        guard let start = e.startDate, let end = e.endDate,
              let next = Calendar.current.date(byAdding: .day, value: 1, to: day),
              start < next, end > day || (start == end && start >= day) else { return nil }
        let startsHere = start >= day, endsHere = end <= next
        return CalendarItem(
            id: "\(e.calendarItemIdentifier)-\(start.timeIntervalSince1970)", kind: .event, itemID: e.calendarItemIdentifier,
            listID: e.calendar?.calendarIdentifier ?? "",
            title: e.title ?? "Event", location: e.location.flatMap { $0.isEmpty ? nil : $0 }, color: color(e.calendar),
            start: start, end: end, isAllDay: e.isAllDay || (!startsHere && !endsHere), isRecurring: e.hasRecurrenceRules)
    }

    /// Declined invitations stay out, as in Calendar.
    private static func isDeclined(_ e: EKEvent) -> Bool {
        e.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }

    private static func color(_ calendar: EKCalendar?) -> RGBColor {
        guard let cg = calendar?.cgColor, let c = NSColor(cgColor: cg)?.usingColorSpace(.sRGB) else {
            return RGBColor(r: 0.5, g: 0.5, b: 0.5)
        }
        return RGBColor(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
    }
}
