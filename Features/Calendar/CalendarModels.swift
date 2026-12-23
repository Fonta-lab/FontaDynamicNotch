import Foundation

/// One line of the calendar: an event or a reminder, on one day.
struct CalendarItem: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case event, reminder }

    /// EventKit's identifier plus the start, because every repeat of an event shares the identifier.
    var id: String
    var kind: Kind
    var itemID: String
    /// Its calendar or reminders list.
    var listID = ""
    var title: String
    var location: String?
    /// The original colour of its calendar or reminders list.
    var color: RGBColor
    var start: Date?
    var end: Date?
    var isAllDay = false
    var isRecurring = false
    var isCompleted = false

    /// All-day events never "end" during their day.
    func hasEnded(at date: Date) -> Bool {
        guard kind == .event, !isAllDay, let end else { return false }
        return end <= date
    }

    /// All-day first, then reminders without a time, then by time.
    static func inOrder(_ a: CalendarItem, _ b: CalendarItem) -> Bool {
        func rank(_ i: CalendarItem) -> Int { i.isAllDay ? 0 : i.start == nil ? 1 : 2 }
        if rank(a) != rank(b) { return rank(a) < rank(b) }
        if let x = a.start, let y = b.start, x != y { return x < y }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }
}

/// A calendar or a reminders list, for the switches in Settings.
struct CalendarList: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    /// iCloud, Google…
    var account: String
    var color: RGBColor
}

/// The 21 days of the disc: 10 back, today, 10 ahead.
enum CalendarRange {
    static let side = 10
    static let count = side * 2 + 1

    static func day(_ index: Int, today: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: index - side, to: today) ?? today
    }
}
