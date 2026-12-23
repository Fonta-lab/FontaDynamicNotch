import AppKit
import SwiftUI

/// The Settings window (SPEC §10). A normal window with a sidebar, like System Settings.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()
    private var window: NSWindow?
    private override init() {}

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 680),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Fonta's Dynamic Notch"
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            // The minimum size has to be on the content: SwiftUI overwrites the window's own.
            w.contentViewController = NSHostingController(rootView: SettingsView().frame(minWidth: 720, minHeight: 520))
            w.setContentSize(NSSize(width: 820, height: 680))
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// Closing takes the views (and the preview) down, so nothing keeps drawing in the background.
    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
    }
}
