import SwiftUI
import UniformTypeIdentifiers

/// Files tab (SPEC §8): the shelf on the left, AirDrop and Trash drop zones on the right.
struct FilesTabView: View {
    @Environment(\.notchScale) private var k
    let theme: Theme
    private var shelf: ShelfStore { .shared }

    var body: some View {
        HStack(spacing: Spacing.m * k) {
            ShelfView(theme: theme)
                .popIn(1)
            AirDropZone(theme: theme)
                .frame(width: 92 * k)
                .popIn(2)
            TrashZone(theme: theme)
                .frame(width: 92 * k)
                .popIn(3)
        }
    }
}

/// The row of files. Drop files here to keep them; drag them out to use them; click to select.
struct ShelfView: View {
    @Environment(\.notchScale) private var k
    let theme: Theme
    private var shelf: ShelfStore { .shared }
    @State private var targeted = false

    var body: some View {
        ZStack {
            NotchPanelBackground(shape: RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous),
                                 tint: theme.primaryText, strength: targeted ? Highlight.selected : Highlight.panel)
            if shelf.items.isEmpty {
                VStack(spacing: Spacing.s) {
                    Image(systemName: "tray.and.arrow.down").font(.notch(.title1, k))
                    Text("Drop files here").font(.notch(.callout, k).weight(.medium))
                }
                .foregroundStyle(theme.secondaryText)
            } else {
                VStack(alignment: .trailing, spacing: Spacing.xxs) {
                    Button("Clear all") { shelf.clear() }
                        .buttonStyle(.plain)
                        .font(.notch(.caption1, k).weight(.semibold))
                        .foregroundStyle(theme.secondaryText)
                        .padding(.trailing, Spacing.m)
                        .padding(.top, Spacing.s)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Spacing.s) {
                            ForEach(shelf.items) { item in
                                ShelfItemView(item: item, selected: shelf.selection.contains(item.id), theme: theme)
                            }
                        }
                        .padding(.horizontal, Spacing.s)
                    }
                    .frame(maxHeight: .infinity)   // files centred in the space under "Clear all"
                    Spacer(minLength: Spacing.m)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous)
                .strokeBorder(theme.primaryText.opacity(targeted ? 0.5 : 0), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
        .dropDestination(for: URL.self) { urls, _ in
            shelf.add(urls)
            return true
        } isTargeted: { targeted = $0 }
        .animation(Motion.feedback, value: targeted)
    }
}

struct ShelfItemView: View {
    @Environment(\.notchScale) private var k
    let item: ShelfItem
    let selected: Bool
    let theme: Theme
    @State private var hovering = false

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Group {
                if let t = item.thumbnail {
                    Image(nsImage: t).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(for: .data)).resizable().aspectRatio(contentMode: .fit)
                }
            }
            .frame(width: 44 * k, height: 44 * k)
            Text(item.name)
                .font(.notch(.caption1, k).weight(.medium))
                .foregroundStyle(theme.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 60 * k, height: 22 * k, alignment: .top)
        }
        .padding(Spacing.xs)
        .background(RoundedRectangle(cornerRadius: theme.buttonRadius, style: .continuous)
            .fill(theme.primaryText.opacity(selected ? Highlight.selected : hovering ? Highlight.hover : 0)))
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button { ShelfStore.shared.remove(item.id) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.notch(.body, k))
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove from shelf")
                .accessibilityLabel("Remove \(item.name) from shelf")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { ShelfStore.shared.toggleSelection(item.id) }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .notchHover { hovering = $0 }
        .help(item.name)
    }
}

/// Drop files here, or click with shelf items selected, to AirDrop them.
struct AirDropZone: View {
    let theme: Theme
    @State private var targeted = false
    @State private var message: String?

    var body: some View {
        DropZoneBox(symbol: "dot.radiowaves.up.forward", title: "AirDrop", message: message,
                    targeted: targeted, shake: 0, theme: theme)
            .accessibilityAddTraits(.isButton)
            .onTapGesture {
                let shelf = ShelfStore.shared
                if shelf.selectedURLs.isEmpty {
                    flash(shelf.items.isEmpty ? "Add files first" : "Select files first")
                } else if !shelf.airDrop(shelf.selectedURLs) {
                    flash("AirDrop unavailable")
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                if !ShelfStore.shared.airDrop(urls) { flash("AirDrop unavailable") }
                return true
            } isTargeted: { targeted = $0 }
    }

    private func flash(_ text: String) {
        message = text
        Task { try? await Task.sleep(for: .seconds(2)); message = nil }
    }
}

/// Drop files here (from the shelf or straight from Finder) to move them to the Trash immediately.
struct TrashZone: View {
    let theme: Theme
    @State private var targeted = false
    @State private var message: String?
    @State private var shakes = 0

    var body: some View {
        DropZoneBox(symbol: targeted ? "trash.fill" : "trash", title: "Trash", message: message,
                    targeted: targeted, shake: shakes, theme: theme)
            .dropDestination(for: URL.self) { urls, _ in
                Task {
                    let failed = await ShelfStore.shared.trash(urls.filter(\.isFileURL))
                    if !failed.isEmpty {
                        if !Motion.reduceMotion { withAnimation(.linear(duration: 0.4)) { shakes += 1 } }
                        message = failed.count == 1 ? "Couldn't trash \(failed[0])" : "Couldn't trash \(failed.count) files"
                        try? await Task.sleep(for: .seconds(2.5))
                        message = nil
                    }
                }
                return true
            } isTargeted: { targeted = $0 }
    }
}

/// Shared look of the AirDrop and Trash zones.
struct DropZoneBox: View {
    @Environment(\.notchScale) private var k
    let symbol: String
    let title: String
    let message: String?
    let targeted: Bool
    let shake: Int
    let theme: Theme

    var body: some View {
        VStack(spacing: Spacing.s) {
            // Fixed icon height, so the AirDrop and Trash labels line up.
            Image(systemName: symbol).font(.notch(.title1, k).weight(.medium))
                .frame(height: 28 * k)
            Text(message ?? title)
                .font(Font.notch(message == nil ? .callout : .caption1, k).weight(.medium))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .foregroundStyle(theme.primaryText.opacity(targeted ? 1 : 0.75))
        .padding(Spacing.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NotchPanelBackground(shape: RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous),
                                         tint: theme.primaryText, strength: targeted ? Highlight.selected : Highlight.panel))
        .overlay(RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous)
            .strokeBorder(theme.primaryText.opacity(targeted ? 0.5 : 0), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        .scaleEffect(targeted ? 1.04 : 1)
        .modifier(ShakeEffect(shakes: CGFloat(shake)))
        .contentShape(Rectangle())
        .animation(Motion.feedback, value: targeted)
    }
}

/// Horizontal shake, used when the Trash zone can't trash a file.
struct ShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(shakes * .pi * 6), y: 0))
    }
}
