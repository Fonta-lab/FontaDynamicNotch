import SwiftUI

/// Settings › Media Player (SPEC §10.5): where the music comes from.
struct MediaPlayerSettingsView: View {
    @Bindable private var store = SettingsStore.shared
    private var music: MusicPlayer { MusicHub.shared.current }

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
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            } header: {
                Text("Source")
            } footer: {
                Text(explanation).font(.caption).foregroundStyle(.secondary)
            }
            if let notice = music.notice {
                Section("Status") {
                    LabeledContent {
                        Button(notice.button) { music.resolveNotice() }
                    } label: {
                        Text(notice.text)
                        if store.settings.mediaSource == .nowPlaying {
                            Text("macOS isn't telling the app what's playing. This can happen after a macOS update. Try again, or choose another source.")
                        }
                    }
                }
            }
        }
    }

    private var explanation: String {
        switch store.settings.mediaSource {
        case .spotify: "Shows and controls the Spotify app."
        case .appleMusic: "Shows and controls the Music app. Some streamed songs don't come with a cover."
        case .nowPlaying: "Shows whatever your Mac is playing, in any app or browser. Buttons the player doesn't support are dimmed, and covers can be less sharp."
        }
    }
}
