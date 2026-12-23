import SwiftUI

/// The open notch's top row, as tall as the notch. Left and right of the real notch, the modules in
/// the user's order (Settings › Notch), without hidden or unavailable ones.
struct TopBarView: View {
    let model: NotchViewModel
    let theme: Theme
    let settings: AppSettings
    let onSelectTab: (NotchTab) -> Void

    var body: some View {
        Group {
            if model.style == .widget { widgetBar } else { classicBar }
        }
        .frame(height: model.geometry.notchRect.height)
    }

    /// Right beside the notch, as in Widget but without pills. An open slider pushes the buttons on its
    /// left (usually Home/Files) towards the panel's edge, where they slide out of sight.
    private var classicBar: some View {
        let g = model.geometry
        let side = max(0, (g.openRect.width - g.notchRect.width) / 2)
        return HStack(spacing: 0) {
            leftGroup
                .fixedSize()
                .padding(.trailing, Spacing.s)
                .frame(width: side, height: g.notchRect.height, alignment: .trailing)
                .mask {   // what slides out fades instead of being cut
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: Spacing.l)
                        Color.black
                    }
                }
            Color.clear.frame(width: g.notchRect.width, height: 1)   // the real notch
            rightGroup
                .fixedSize()
                .padding(.leading, Spacing.s)
                .frame(width: side, alignment: .leading)
        }
    }

    /// With Home/Files first there's always room. In another order the slider may have to be shorter.
    private var sliderWidth: CGFloat {
        guard model.style == .classic, leftModules.first != .homeFiles else { return 64 }
        let g = model.geometry
        let room = (g.openRect.width - g.notchRect.width) / 2 - Spacing.s * 2
        return min(64, max(24, room - leftGroupWidth - BrightnessControl.gaps))
    }

    /// The left group with no slider open.
    private var leftGroupWidth: CGFloat {
        leftModules.reduce(0) { $0 + ($1 == .homeFiles ? 24 * 2 + Spacing.xxs * 2 + Spacing.xs : BrightnessControl.width) }
            + Spacing.xs * CGFloat(max(0, leftModules.count - 1))
    }

    /// Two pills right beside the notch, wherever the widgets are. They grow away from the notch.
    private var widgetBar: some View {
        let g = model.geometry
        let side = max(0, g.notchRect.minX)
        return HStack(spacing: 0) {
            pill(shown: !leftModules.isEmpty, onFrame: { model.leftPill = $0 }) { leftGroup }
                .padding(.trailing, WidgetMetrics.verticalMargin)
                .frame(width: side, alignment: .trailing)
            Color.clear.frame(width: g.notchRect.width, height: 1)   // the real notch
            pill(shown: !rightModules.isEmpty, onFrame: { model.rightPill = $0 }) { rightGroup }
                .padding(.leading, WidgetMetrics.verticalMargin)
                .frame(width: side, alignment: .leading)
        }
        .environment(\.notchScale, g.topBarScale)
    }

    /// `onFrame` gets the pill's place in the panel (for the hover and click area), empty when hidden.
    @ViewBuilder private func pill(shown: Bool, onFrame: @escaping (CGRect) -> Void,
                                   @ViewBuilder content: () -> some View) -> some View {
        if shown {
            content()
                .padding(Spacing.xxs * model.geometry.topBarScale)
                .background { NotchPanelBackground(shape: Capsule(), tint: theme.primaryText) }
                .popIn(0)
                .fixedSize()
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onFrame($0) }
                .onDisappear { onFrame(.zero) }
        } else {
            Color.clear.frame(width: 0, height: 0)
        }
    }

    /// Left buttons in the user's order, without hidden or unavailable ones.
    private var leftModules: [TopModule] {
        settings.leftModules.filter { module in
            guard settings.isVisible(module) else { return false }
            switch module {
            case .screenBrightness: return model.showsScreenBrightness
            case .keyboardBrightness: return model.showsKeyboardBrightness
            default: return true
            }
        }
    }

    private var rightModules: [TopModule] {
        settings.rightModules.filter { settings.isVisible($0) && ($0 != .battery || BatteryService.shared.isPresent) }
    }

    private var leftGroup: some View {
        HStack(spacing: Spacing.xs * (model.style == .widget ? model.geometry.topBarScale : 1)) {
            ForEach(leftModules) { leftItem($0) }
        }
    }

    private var rightGroup: some View {
        HStack(spacing: Spacing.xs * (model.style == .widget ? model.geometry.topBarScale : 1)) {
            ForEach(rightModules) { module in
                switch module {
                case .battery: BatteryView(theme: scaledTheme)
                case .openSettings: OpenSettingsButton(theme: scaledTheme)
                default: EmptyView()
                }
            }
        }
    }

    private var scaledTheme: Theme {
        guard model.style == .widget else { return theme }
        var t = theme
        let k = model.geometry.topBarScale
        t.topBarIconSize *= k
        t.sliderHeight *= k
        t.knobSize *= k
        return t
    }

    @ViewBuilder private func leftItem(_ module: TopModule) -> some View {
        let spring = settings.animations.brightness.animation
        switch module {
        case .homeFiles:
            TabSwitchView(selected: model.tab, theme: scaledTheme, onSelect: onSelectTab)
                .padding(.trailing, Spacing.xs)
        case .screenBrightness:
            BrightnessControl(kind: .screen, theme: scaledTheme, spring: spring, sliderWidth: sliderWidth)
        case .keyboardBrightness:
            BrightnessControl(kind: .keyboard, theme: scaledTheme, spring: spring, sliderWidth: sliderWidth)
        default:
            EmptyView()
        }
    }
}
