import Foundation
import Observation

/// The selected music source (Settings › Media Player). Only that one listens and works; the others
/// are stopped and hold nothing.
@MainActor @Observable
final class MusicHub {
    static let shared = MusicHub()

    private(set) var current: MusicPlayer = SpotifyService.shared
    @ObservationIgnored private var started = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        current = Self.player(for: SettingsStore.shared.settings.mediaSource)
        current.start()
        observe()
    }

    func stop() { current.stop() }

    private static func player(for source: MediaSource) -> MusicPlayer {
        switch source {
        case .spotify: SpotifyService.shared
        case .appleMusic: AppleMusicService.shared
        case .nowPlaying: NowPlayingService.shared
        }
    }

    private func observe() {
        withObservationTracking {
            _ = SettingsStore.shared.settings.mediaSource
        } onChange: {
            Task { @MainActor in MusicHub.shared.sourceChanged() }
        }
    }

    private func sourceChanged() {
        let new = Self.player(for: SettingsStore.shared.settings.mediaSource)
        if new !== current {
            current.stop()
            new.start()
            current = new
        }
        observe()
    }
}
