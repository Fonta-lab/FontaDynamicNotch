import SwiftUI

/// Shared look of the tool pages, so the timer and stopwatch match.
enum ToolPanelStyle {
    /// The big time: Large Title, semibold, digits that don't jitter.
    static func valueFont(_ scale: CGFloat) -> Font { .notch(.largeTitle, scale).weight(.semibold).monospacedDigit() }
}

/// The timer and the stopwatch as two pages side by side. A sideways two-finger swipe moves between
/// them: the page follows the fingers, then snaps, one page per swipe. The two dots do the same.
struct ToolPanelView: View {
    let theme: Theme
    let spring: Animation
    private var tools: ToolState { .shared }
    @Environment(\.notchScale) private var k
    @Environment(\.notchFloating) private var floating

    /// The page in place (index in Tool.allCases); animated when it changes.
    @State private var page: Int
    /// How far the fingers have moved the pages.
    @State private var drag: CGFloat = 0
    @State private var dragging = false
    /// Both pages exist only while they move, so a page that isn't showing never draws or takes scrolls.
    @State private var moving = false
    @State private var width: CGFloat = 1

    init(theme: Theme, spring: Animation) {
        self.theme = theme
        self.spring = spring
        _page = State(initialValue: Self.index(ToolState.shared.selected))
    }

    private static func index(_ tool: Tool) -> Int { Tool.allCases.firstIndex(of: tool) ?? 0 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous)
        let side = (floating ? 10 : Spacing.s) * k
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ForEach(Array(Tool.allCases.enumerated()), id: \.element) { i, tool in
                    if i == page || moving {
                        toolView(tool)
                            .padding(.horizontal, side)
                            .padding(.top, side)
                            .padding(.bottom, bottomSpace)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .offset(x: CGFloat(i) * geo.size.width)
                            .transition(.identity)
                            .accessibilityHidden(i != page)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .offset(x: drag - CGFloat(page) * geo.size.width)
        }
        .clipShape(shape)
        .overlay(alignment: .bottom) {
            PageDots(theme: theme, page: page).frame(height: bottomSpace)
        }
        .background { NotchPanelBackground(shape: shape, tint: theme.primaryText) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(1, $0) }
        .contentShape(shape)
        .onSidewaysSwipe { swipe($0) }
        .onChange(of: tools.selected) { _, tool in settle(on: Self.index(tool)) }
    }

    /// Under the buttons, where the page dots sit.
    private var bottomSpace: CGFloat { (floating ? 15 : 12) * k }

    @ViewBuilder private func toolView(_ tool: Tool) -> some View {
        switch tool {
        case .timer: TimerPanelView(theme: theme)
        case .stopwatch: StopwatchPanelView(theme: theme)
        }
    }

    // MARK: Swipe

    private func swipe(_ phase: SwipeRouter.Phase) {
        switch phase {
        case .changed(let dx):
            if !dragging { dragging = true; moving = true }
            // Past the first and last page it follows less and less.
            let outside = (page == 0 && drag + dx > 0) || (page == Tool.allCases.count - 1 && drag + dx < 0)
            drag = min(width, max(-width, drag + (outside ? dx * 0.3 : dx)))
        case .ended(let velocity):
            dragging = false
            // A flick is enough, or moving about a third of the page.
            var step = 0
            if drag < 0, velocity < -250 || (drag < -width * 0.35 && velocity < 250) { step = 1 }
            if drag > 0, velocity > 250 || (drag > width * 0.35 && velocity > -250) { step = -1 }
            let target = min(Tool.allCases.count - 1, max(0, page + step))
            if target == page { settle(on: page) } else { tools.select(Tool.allCases[target]) }
        }
    }

    private func settle(on target: Int) {
        guard target != page || drag != 0 || moving else { return }
        dragging = false
        moving = true
        guard !Motion.reduceMotion else {
            page = target
            drag = 0
            moving = false
            return
        }
        withAnimation(spring, completionCriteria: .logicallyComplete) {
            page = target
            drag = 0
        } completion: {
            if !dragging, drag == 0, page == target { moving = false }
        }
    }
}

/// Which page is showing; click one to go there.
private struct PageDots: View {
    let theme: Theme
    let page: Int
    @Environment(\.notchScale) private var k

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Tool.allCases.enumerated()), id: \.element) { i, tool in
                Button { ToolState.shared.select(tool) } label: {
                    Circle()
                        .fill(theme.primaryText.opacity(i == page ? 0.9 : 0.35))
                        .frame(width: 5 * k, height: 5 * k)
                        .frame(width: 13 * k)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tool.title)
                .accessibilityLabel(tool.title)
                .accessibilityAddTraits(i == page ? .isSelected : [])
            }
        }
        .animation(Motion.feedback, value: page)
    }
}

/// Top-bar buttons right of the notch: Timer, Stopwatch. The selected one is highlighted.
struct ToolButtonsView: View {
    let theme: Theme
    /// Visible tools in the user's order.
    let tools: [Tool]
    /// Called after a tool is picked (switches back to the Home tab).
    var onPick: () -> Void = {}
    private var state: ToolState { .shared }
    @Environment(\.notchScale) private var k

    var body: some View {
        HStack(spacing: Spacing.xs * k) {
            ForEach(tools, id: \.self) { tool in
                switch tool {
                case .timer: button(.timer, "timer", running: TimerStore.shared.isRunning)
                case .stopwatch: button(.stopwatch, "stopwatch", running: StopwatchStore.shared.isRunning)
                }
            }
        }
    }

    private func button(_ tool: Tool, _ symbol: String, running: Bool) -> some View {
        let selected = state.selected == tool
        return Button { state.select(tool); onPick() } label: {
            Image(systemName: symbol)
                .font(.system(size: theme.topBarIconSize, weight: .semibold))
                .foregroundStyle(theme.iconColor.opacity(selected ? 1 : 0.6))
                .frame(width: 28 * k, height: TopBarMetrics.itemHeight * k)
                .background(Capsule().fill(theme.primaryText.opacity(selected ? Highlight.selected : 0)))
                .overlay(alignment: .topTrailing) {
                    if running {
                        Circle().fill(theme.accent).frame(width: 4 * k, height: 4 * k).offset(x: -3 * k, y: 3 * k)
                    }
                }
        }
        .buttonStyle(NotchButtonStyle(radius: TopBarMetrics.itemHeight * k / 2, tint: theme.primaryText))
        .help(tool.title)
        .accessibilityLabel(tool.title)
        .accessibilityValue(running ? "Running" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
