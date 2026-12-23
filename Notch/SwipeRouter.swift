import SwiftUI
import AppKit

/// Two-finger sideways swipes inside the notch. Every scroll event of the panel passes through here
/// before any view sees it. At the start of each gesture over a swipe area the first few points
/// decide its direction, and the whole gesture keeps it:
/// - sideways: the swipe area gets it and nothing else does;
/// - up/down: the views underneath get all of it (timer digits, lap list), as if this wasn't here.
@MainActor
final class SwipeRouter {
    enum Phase: Equatable {
        /// The fingers moved this far sideways (right = positive), whatever the natural-scrolling setting.
        case changed(CGFloat)
        /// The fingers lifted, moving at this speed (points per second; 0 if they had stopped).
        case ended(velocity: CGFloat)
    }

    private struct Zone {
        var frame: CGRect
        var handler: (Phase) -> Void
    }

    private enum Gesture {
        /// No gesture, or one that didn't start over a swipe area.
        case passing
        /// Direction not clear yet: the events wait here, so nothing is lost if it's vertical.
        case undecided(UUID, [NSEvent])
        case sideways(UUID)
    }

    /// Movement needed to tell the direction.
    static let lockDistance: CGFloat = 4

    private var zones: [UUID: Zone] = [:]
    private var gesture = Gesture.passing
    private var total = CGSize.zero
    private var velocity: CGFloat = 0
    private var lastTime: TimeInterval = 0
    /// The glide after a sideways swipe is ignored.
    private var ignoresMomentum = false

    func setZone(_ id: UUID, frame: CGRect, handler: @escaping (Phase) -> Void) {
        zones[id] = Zone(frame: frame, handler: handler)
    }

    func removeZone(_ id: UUID) { zones[id] = nil }

    /// Takes one scroll event at `point` (panel coordinates, origin top-left) and returns the events
    /// the views should get now.
    func route(_ event: NSEvent, at point: CGPoint) -> [NSEvent] {
        if !event.momentumPhase.isEmpty { return ignoresMomentum ? [] : [event] }
        if event.phase.isEmpty { return [event] }   // a mouse wheel: no gesture to follow

        if event.phase.contains(.mayBegin) || event.phase.contains(.began) {
            gesture = .passing
            ignoresMomentum = false
            total = .zero
            velocity = 0
            lastTime = event.timestamp
            guard let id = zones.first(where: { $0.value.frame.contains(point) })?.key else { return [event] }
            if event.phase.contains(.mayBegin) { return [] }   // fingers resting, nothing to show yet
            gesture = .undecided(id, [])
        }

        let finished = event.phase.contains(.ended) || event.phase.contains(.cancelled)
        switch gesture {
        case .passing:
            return [event]
        case .undecided(let id, let waiting):
            let held = waiting + [event]
            total.width += event.scrollingDeltaX
            total.height += event.scrollingDeltaY
            if hypot(total.width, total.height) >= Self.lockDistance {
                if abs(total.width) > abs(total.height) {
                    gesture = .sideways(id)
                    ignoresMomentum = true
                    track(event)
                    zones[id]?.handler(.changed(Self.fingerDirection(total.width, event)))
                    if finished { finish(id, event) }
                    return []
                }
                gesture = .passing
                return held
            }
            gesture = finished ? .passing : .undecided(id, held)
            return finished ? held : []
        case .sideways(let id):
            if finished {
                finish(id, event)
            } else {
                track(event)
                zones[id]?.handler(.changed(Self.fingerDirection(event.scrollingDeltaX, event)))
            }
            return []
        }
    }

    private func finish(_ id: UUID, _ event: NSEvent) {
        let stopped = event.timestamp - lastTime > 0.08 || event.phase.contains(.cancelled)
        zones[id]?.handler(.ended(velocity: stopped ? 0 : velocity))
        gesture = .passing
    }

    private func track(_ event: NSEvent) {
        let dt = event.timestamp - lastTime
        lastTime = event.timestamp
        guard dt > 0 else { return }
        let now = Self.fingerDirection(event.scrollingDeltaX, event) / dt
        velocity = velocity * 0.4 + now * 0.6
    }

    private static func fingerDirection(_ dx: CGFloat, _ event: NSEvent) -> CGFloat {
        event.isDirectionInvertedFromDevice ? dx : -dx
    }
}

extension EnvironmentValues {
    @Entry var notchSwipes: SwipeRouter? = nil
}

/// Makes a view a swipe area while it's on screen.
private struct SidewaysSwipe: ViewModifier {
    let action: (SwipeRouter.Phase) -> Void
    @Environment(\.notchSwipes) private var router
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                router?.setZone(id, frame: frame, handler: action)
            }
            .onDisappear { router?.removeZone(id) }
    }
}

extension View {
    /// `action` must only use state that stays valid between updates (`@State`, shared stores).
    func onSidewaysSwipe(perform action: @escaping (SwipeRouter.Phase) -> Void) -> some View {
        modifier(SidewaysSwipe(action: action))
    }
}
