import SwiftUI

/// The calendar: month and day disc on top, the selected day's events and reminders scrolling
/// underneath. Used as a widget and as Classic's optional block; as a widget it brings its own background.
struct CalendarPanelView: View {
    let theme: Theme
    private var store: CalendarStore { .shared }
    /// New every time the notch opens, so it always starts on today.
    @State private var motion = DiscMotion()
    @Environment(\.notchScale) private var k
    @Environment(\.notchFloating) private var floating
    @Environment(\.notchIsPreview) private var isPreview

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous)
        Group {
            switch usesSample ? .allowed : store.eventAccess {
            case .allowed: calendar
            case .notAsked:
                message("See your events and reminders here", button: "Allow calendar access") { store.requestAccess() }
            case .denied:
                message("Calendar access is off for this app", button: "Open System Settings") { store.openPrivacySettings() }
            }
        }
        .padding(.horizontal, (floating ? 13 : Spacing.s) * k)
        .padding(.top, (floating ? 11 : Spacing.xs) * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .background { if floating { NotchPanelBackground(shape: shape, tint: theme.primaryText) } }
        .contentShape(shape)
        .onAppear { store.appeared() }
        .onDisappear { store.disappeared() }
        .onChange(of: store.today) { motion.reset() }
    }

    private var usesSample: Bool { isPreview && store.eventAccess != .allowed }

    private var calendar: some View {
        let settings = SettingsStore.shared.settings
        let day = CalendarRange.day(motion.selected, today: store.today)
        return VStack(spacing: Spacing.xs * k) {
            HStack(spacing: Spacing.s * k) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(day, format: .dateTime.month(.abbreviated))
                        .font(.system(size: 15 * k, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Text(day, format: .dateTime.year())
                        .font(.system(size: 13 * k))
                        .foregroundStyle(theme.secondaryText)
                }
                .lineLimit(1)
                .frame(width: 38 * k, alignment: .leading)
                .accessibilityElement(children: .combine)
                DayDisc(motion: motion, today: store.today, theme: theme)
            }
            DayList(items: (usesSample ? CalendarSample.items(on: day, today: store.today) : store.items(on: day)).filter(settings.shows),
                    isToday: day == store.today, isLoaded: store.isLoaded || usesSample, theme: theme, settings: settings)
                .id(day)   // each day starts at its own place in the list
        }
        // Sideways anywhere on the calendar turns the disc; up and down scrolls the list.
        .onSidewaysSwipe { phase in
            let spacing = Double(DayDisc.spacing * k)
            switch phase {
            case .changed(let dx): motion.drag(days: -Double(dx) / spacing)
            case .ended(let v): motion.release(velocity: -Double(v) / spacing)
            }
        }
    }

    private func message(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: Spacing.s * k) {
            Image(systemName: "calendar").font(.notch(.title2, k)).foregroundStyle(theme.iconColor)
            Text(text).font(.notch(.callout, k).weight(.semibold)).foregroundStyle(theme.secondaryText)
                .multilineTextAlignment(.center)
            Button(button, action: action)
                .buttonStyle(NotchButtonStyle(radius: theme.buttonRadius, filled: true, tint: theme.primaryText))
                .font(.notch(.subheadline, k).weight(.semibold))
                .foregroundStyle(theme.primaryText)
        }
        .padding(.bottom, Spacing.s * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One day's list. Starts at the first event that hasn't ended.
private struct DayList: View {
    let items: [CalendarItem]
    let isToday: Bool
    let isLoaded: Bool
    let theme: Theme
    let settings: AppSettings
    @Environment(\.notchScale) private var k
    /// Reminders ticked off here stay visible (and can be unticked) until the list is shown again.
    @State private var tickedHere: Set<String> = []

    var body: some View {
        let shown = items.filter { !$0.isCompleted || !settings.hideCompletedReminders || tickedHere.contains($0.id) }
        if shown.isEmpty {
            HStack(spacing: Spacing.s * k) {
                if isLoaded {
                    Image(systemName: isToday ? "sun.max.fill" : "calendar.badge.checkmark")
                    Text(isToday ? "Nothing planned today" : "Nothing planned")
                }
            }
            .font(.notch(.callout, k).weight(.medium))
            .foregroundStyle(theme.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Once a minute, so events dim when they end.
            TimelineView(.everyMinute) { ctx in
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(shown) { item in
                                if item.id != shown.first?.id {
                                    Rectangle().fill(theme.primaryText.opacity(0.12)).frame(height: 0.5)
                                        .padding(.leading, 9 * k)
                                }
                                CalendarRow(item: item, dimmed: isToday && item.hasEnded(at: ctx.date),
                                            fullTitle: settings.showFullEventTitles, theme: theme) {
                                    tickedHere.insert(item.id)
                                    CalendarStore.shared.toggle(item)
                                }
                                .id(item.id)
                            }
                        }
                        .padding(.bottom, Spacing.m * k)
                    }
                    // The last line fades out instead of being cut by the edge.
                    .mask {
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14 * k)
                        }
                    }
                    .onChange(of: items.map(\.id), initial: true) { scrollToNext(shown, proxy) }
                }
            }
        }
    }

    private func scrollToNext(_ shown: [CalendarItem], _ proxy: ScrollViewProxy) {
        guard isToday, settings.scrollToNextEvent, let next = shown.first(where: { $0.kind == .event && !$0.isAllDay && !$0.hasEnded(at: Date()) }) else { return }
        DispatchQueue.main.async { proxy.scrollTo(next.id, anchor: .top) }
    }
}

private struct CalendarRow: View {
    let item: CalendarItem
    let dimmed: Bool
    let fullTitle: Bool
    let theme: Theme
    let onToggle: () -> Void
    @Environment(\.notchScale) private var k

    var body: some View {
        HStack(alignment: .center, spacing: 6 * k) {
            switch item.kind {
            case .event:
                Button { CalendarStore.shared.openInCalendar(item) } label: {
                    HStack(alignment: .center, spacing: 6 * k) {
                        Capsule().fill(item.color.color).frame(width: 3 * k)
                        details
                        times
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open in Calendar")
            case .reminder:
                Button(action: onToggle) {
                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13 * k, weight: .medium))
                        .foregroundStyle(item.color.color)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 15 * k, height: 20 * k)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.isCompleted ? "Mark as not done" : "Mark as done")
                details
                times
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 3 * k)
        .opacity(dimmed || item.isCompleted ? 0.45 : 1)
        .accessibilityElement(children: item.kind == .event ? .combine : .contain)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(item.title)
                .font(.notch(.subheadline, k).weight(.semibold))
                .foregroundStyle(theme.primaryText)
                .lineLimit(fullTitle ? nil : 2)
                .strikethrough(item.kind == .reminder && item.isCompleted)
            if let place = item.location, !place.isEmpty {
                Text(place.replacingOccurrences(of: "\n", with: ", "))
                    .font(.system(size: 9.5 * k))
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 20 * k, alignment: .leading)
    }

    private var times: some View {
        VStack(alignment: .trailing, spacing: 0) {
            if item.isAllDay {
                Text("All-day").foregroundStyle(theme.secondaryText)
            } else {
                if let start = item.start { Text(start, format: .dateTime.hour().minute()).foregroundStyle(theme.primaryText) }
                if let end = item.end { Text(end, format: .dateTime.hour().minute()).foregroundStyle(theme.secondaryText) }
            }
        }
        .font(.system(size: 10 * k, weight: .medium).monospacedDigit())
        .lineLimit(1)
        .fixedSize()
    }
}
