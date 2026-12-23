import SwiftUI
import AppKit

/// Where the disc is and how it's turning. Its position is a number of days from the first one: 10 is
/// today, 10.5 is halfway to tomorrow. The movement is a formula of time, so it can be caught mid-turn
/// at exactly the place it's drawn.
@MainActor @Observable
final class DiscMotion {
    static let last = Double(CalendarRange.count - 1)

    /// Slides to `target`, slowing down like a wheel with friction.
    private struct Glide {
        var start: Double, target: Double
        var velocity: Double   // days per second at the start
        var rate: Double       // how quickly it slows down
        var began: Date

        func position(at date: Date) -> Double {
            let t = max(0, date.timeIntervalSince(began))
            let d = start - target
            return target + (d + (velocity + rate * d) * t) * exp(-rate * t)
        }
        var duration: Double { min(2.5, log(max(1, abs(start - target) + abs(velocity) / rate) * 200) / rate) }
    }

    private var resting = Double(CalendarRange.side)
    private var glide: Glide?
    /// The day whose events are shown: the centred one while turning by hand, and the one it will stop
    /// at once let go.
    private(set) var selected = CalendarRange.side
    /// Whether it has to be redrawn every frame.
    private(set) var isGliding = false
    @ObservationIgnored private var endTask: Task<Void, Never>?

    func position(at date: Date) -> Double { Self.softened(glide?.position(at: date) ?? resting) }

    /// Past the first and last day it gives way less and less.
    private static func softened(_ p: Double) -> Double {
        if p < 0 { return p * 0.3 }
        if p > last { return last + (p - last) * 0.3 }
        return p
    }

    private static func nearest(_ p: Double) -> Int { Int(min(last, max(0, p.rounded()))) }

    /// Follows the fingers.
    func drag(days: Double) {
        let now = glide?.position(at: Date()) ?? resting
        stop(at: min(Self.last + 1.5, max(-1.5, now + days)))
        select(Self.nearest(resting))
    }

    /// Let go at this speed: keeps turning as far as friction allows, to the nearest day.
    func release(velocity: Double) {
        let friction = 4.5
        turn(to: Self.nearest(resting + velocity / friction), velocity: velocity)
    }

    func turn(to day: Int, velocity: Double = 0) {
        let now = glide?.position(at: Date()) ?? resting
        let target = Double(min(CalendarRange.count - 1, max(0, day)))
        select(Int(target))
        guard !Motion.reduceMotion else { return stop(at: target) }
        // The rate that makes the glide start at exactly the speed of the fingers.
        let distance = target - now
        let rate = distance * velocity > 0 ? min(14, max(4.5, abs(velocity / distance))) : 9
        let g = Glide(start: now, target: target, velocity: velocity, rate: rate, began: Date())
        glide = g
        isGliding = true
        endTask?.cancel()
        endTask = Task {
            try? await Task.sleep(for: .seconds(g.duration))
            guard !Task.isCancelled else { return }
            stop(at: target)
        }
    }

    func reset() {
        stop(at: Double(CalendarRange.side))
        select(CalendarRange.side)
    }

    private func stop(at p: Double) {
        endTask?.cancel()
        glide = nil
        resting = p
        if isGliding { isGliding = false }
    }

    private func select(_ day: Int) { if selected != day { selected = day } }
}

/// The day strip, printed on the rim of a disc seen from the front: the centre day faces you, the
/// others turn away, narrower, closer together and fainter. Flat with Reduce Motion.
struct DayDisc: View {
    let motion: DiscMotion
    let today: Date
    let theme: Theme
    @Environment(\.notchScale) private var k

    /// Between two days at the centre, at 100 %.
    static let spacing: CGFloat = 34
    static let height: CGFloat = 40

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: !motion.isGliding)) { ctx in
                face(position: motion.position(at: ctx.date), width: geo.size.width)
            }
        }
        .frame(height: Self.height * k)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Day")
        .accessibilityValue(CalendarRange.day(motion.selected, today: today).formatted(date: .complete, time: .omitted))
        .accessibilityAdjustableAction { direction in
            motion.turn(to: motion.selected + (direction == .increment ? 1 : -1))
        }
    }

    private func face(position: Double, width: CGFloat) -> some View {
        let radius = width / 2
        let flat = Motion.reduceMotion
        let step = asin(min(1, Self.spacing * k / radius))
        return ZStack {
            if !flat {
                // The rim catches the light in the middle and falls into shadow at the sides.
                RoundedRectangle(cornerRadius: 10 * k, style: .continuous)
                    .fill(LinearGradient(stops: [.init(color: .black.opacity(0.22), location: 0),
                                                 .init(color: theme.primaryText.opacity(0.05), location: 0.3),
                                                 .init(color: theme.primaryText.opacity(0.09), location: 0.5),
                                                 .init(color: theme.primaryText.opacity(0.05), location: 0.7),
                                                 .init(color: .black.opacity(0.22), location: 1)],
                                         startPoint: .leading, endPoint: .trailing))
            }
            RoundedRectangle(cornerRadius: 9 * k, style: .continuous)
                .fill(Color.blue.opacity(0.32))
                .frame(width: Self.spacing * k)
            ForEach(0..<CalendarRange.count, id: \.self) { i in
                let angle = (Double(i) - position) * step
                if flat ? abs(Double(i) - position) * Self.spacing * k < radius + 10 : abs(angle) < 1.45 {
                    let facing = flat ? 1 : cos(angle)
                    let edge = flat ? max(0, 1 - pow(abs(Double(i) - position) * Self.spacing * k / radius, 4)) : pow(facing, 1.4)
                    Button { motion.turn(to: i) } label: {
                        DayCell(date: CalendarRange.day(i, today: today), isToday: i == CalendarRange.side, theme: theme)
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(x: facing, y: 0.82 + 0.18 * facing)
                    .opacity(edge)
                    .offset(x: flat ? (Double(i) - position) * Self.spacing * k : radius * sin(angle))
                    .zIndex(facing)
                }
            }
        }
        .frame(width: width, height: Self.height * k)
        .clipShape(RoundedRectangle(cornerRadius: 10 * k, style: .continuous))
        // One light tick for every day that passes the centre (felt on trackpads that can).
        .onChange(of: Int(position.rounded())) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }
}

/// Short weekday above the number; today's number sits in a blue circle.
private struct DayCell: View {
    let date: Date
    let isToday: Bool
    let theme: Theme
    @Environment(\.notchScale) private var k

    var body: some View {
        VStack(spacing: 1 * k) {
            Text(date, format: .dateTime.weekday(.abbreviated))
                .font(.system(size: 9 * k, weight: .medium))
                .foregroundStyle(theme.primaryText.opacity(0.8))
            Text(date, format: .dateTime.day())
                .font(.system(size: 13 * k, weight: .semibold).monospacedDigit())
                .foregroundStyle(isToday ? .white : theme.primaryText)
                .frame(width: 21 * k, height: 21 * k)
                .background { if isToday { Circle().fill(Color.blue) } }
        }
        .lineLimit(1)
        .fixedSize()
        .frame(width: DayDisc.spacing * k, height: DayDisc.height * k)
        .contentShape(Rectangle())
    }
}
