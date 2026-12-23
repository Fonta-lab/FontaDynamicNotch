import AppKit

/// Borderless, non-activating panel that sits above the menu bar on every Space.
final class NotchPanel: NSPanel {
    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // Above menu-bar items (level 25), below menus and system alerts.
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        // No .fullScreenAuxiliary: full-screen hiding is handled by FullscreenDetector (M0 result).
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    var onRightMouseDown: ((NSEvent) -> Void)?

    /// Sees every scroll event first and returns the ones the views should get (SwipeRouter).
    var routeScroll: ((NSEvent) -> [NSEvent])?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .rightMouseDown, let handler = onRightMouseDown {
            handler(event)
            return
        }
        if event.type == .scrollWheel, let routeScroll {
            for e in routeScroll(event) { super.sendEvent(e) }
            return
        }
        super.sendEvent(event)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Never let AppKit push the panel below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
