import SwiftUI

/// Settings › Media Player (SPEC §10.5): where the music comes from.
struct MediaPlayerSettingsView: View {
    @Bindable private var store = SettingsStore.shared

    var body: some View {
        Form {
            Section {
                ForEach(MediaSource.allCases) { source in
                    let selected = store.settings.mediaSource == source
                    Button { store.settings.mediaSource = source } label: {
                        HStack {
                            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(selected ? Color.accentColor : .secondary)
                            Text(source.title)
                            Spacer()
                            if !source.isAvailable { Text("Not available yet").foregroundStyle(.secondary) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!source.isAvailable)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            } header: {
                Text("Source")
            } footer: {
                Text("The player, the closed notch and the artwork tint follow this source.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
