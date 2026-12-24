import SwiftUI
import AppKit

/// Keeps the glass of the floating widgets even. When only a small part of the panel changes (a button
/// under the mouse, a slider), macOS redraws just that part, and the glass there no longer matches the
/// rest: a straight vertical line shows behind the player. This redraws the whole panel all the time the
/// notch is open: an almost invisible layer whose opacity changes on every frame, run by Core Animation.
///
/// Don't make it stop while the mouse is still: that was tried, and the glass still glitched.
/// Screenshots and recordings never show the problem (macOS 27.3): check changes here by eye.
struct GlassRedraw: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { RedrawView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class RedrawView: NSView {
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.backgroundColor = .black
            alphaValue = 0.01
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0.008
            a.toValue = 0.014
            a.duration = 0.5
            a.autoreverses = true
            a.repeatCount = .infinity
            a.isRemovedOnCompletion = false
            layer?.add(a, forKey: "redraw")
        }
    }
}
