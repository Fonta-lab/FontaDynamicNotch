import AppKit

/// Watches mouse movement everywhere (no permission needed, verified in M0) and reports the position.
/// Event-driven only: nothing runs while the mouse is still.
/// It stops listening while one of the app's menus is open: a global monitor takes the mouse moves the menu
/// needs, and its highlight lags or sticks (measured on macOS 27.3: up to 1.25 s late, 0.03 s without it).
@MainActor
final class MouseTracker {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var onEvent: (@MainActor (Kind, NSPoint) -> Void)?
    private var menuObservers: [NSObjectProtocol] = []

    var isListening: Bool { globalMonitor != nil }

    enum Kind { case moved, dragged, down, up }

    func start(onEvent: @escaping @MainActor (Kind, NSPoint) -> Void) {
        stop()
        self.onEvent = onEvent
        listen()
        let center = NotificationCenter.default
        menuObservers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.removeMonitors() }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.listen()
                    self.onEvent?(.moved, NSEvent.mouseLocation)   // catch up with where the mouse is now
                }
            },
        ]
    }

    private func listen() {
        guard globalMonitor == nil, let onEvent else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        let handle: (NSEvent) -> Void = { event in
            let kind: Kind = switch event.type {
            case .leftMouseDown: .down
            case .leftMouseUp: .up
            case .leftMouseDragged: .dragged
            default: .moved
            }
            MainActor.assumeIsolated { onEvent(kind, NSEvent.mouseLocation) }
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handle)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            handle(event)
            return event
        }
    }

    func stop() {
        menuObservers.forEach(NotificationCenter.default.removeObserver)
        menuObservers = []
        onEvent = nil
        removeMonitors()
    }

    private func removeMonitors() {
        if let g = globalMonitor { NSEvent.removeMonitor(g) }
        if let l = localMonitor { NSEvent.removeMonitor(l) }
        globalMonitor = nil
        localMonitor = nil
    }
}
