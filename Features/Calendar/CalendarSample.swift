import Foundation

/// Made-up events for the preview in Settings, when the app has no calendar access.
@MainActor
enum CalendarSample {
    static func items(on day: Date, today: Date) -> [CalendarItem] {
        guard day == today else { return [] }
        // Always a little later than now, so none of them has ended.
        let hour = Calendar.current.dateInterval(of: .hour, for: Date())?.end ?? Date()
        func at(_ h: Double) -> Date { hour.addingTimeInterval(h * 3600) }
        return [
            CalendarItem(id: "s1", kind: .event, itemID: "s1", title: "Coffee with Sam", location: "Corner café",
                         color: RGBColor(r: 0.2, g: 0.6, b: 1), start: at(0), end: at(0.5)),
            CalendarItem(id: "s2", kind: .reminder, itemID: "s2", title: "Water the plants",
                         color: RGBColor(r: 1, g: 0.58, b: 0), start: at(1)),
            CalendarItem(id: "s3", kind: .event, itemID: "s3", title: "Film night",
                         color: RGBColor(r: 0.7, g: 0.35, b: 0.9), start: at(2), end: at(4)),
        ]
    }
}
