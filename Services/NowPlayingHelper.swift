import Foundation

/// What the Mac is playing at one moment, as reported by the helper.
struct NowPlayingSnapshot: Sendable {
    var track: MusicTrack?
    var playing = false
    var position: Double = 0
    var positionDate = Date()
    var rate: Double = 1
    /// nil when the player doesn't say.
    var shuffling: Bool?
    var repeating: Bool?
    /// MediaRemote command numbers the player accepts right now.
    var commands: Set<Int> = []
    var artwork: Data?
    /// Goes up with every new cover, so the same one isn't decoded again.
    var artworkVersion = 0
}

/// Runs the bundled mediaremote-adapter (ThirdParty/). Since macOS 15.4 normal apps can't read what
/// the Mac is playing, but /usr/bin/perl can, so the adapter runs inside it.
final class NowPlayingHelper: @unchecked Sendable {
    private let onUpdate: @Sendable (NowPlayingSnapshot) -> Void
    private let onExit: @Sendable () -> Void
    private let process = Process()
    private let lifeline = Pipe()
    // Only touched by the output's reader, one call at a time.
    private var buffer = Data()
    private var info: [String: Any] = [:]
    private var artwork: Data?
    private var artworkVersion = 0

    /// `onUpdate` and `onExit` are called off the main thread.
    init(onUpdate: @escaping @Sendable (NowPlayingSnapshot) -> Void, onExit: @escaping @Sendable () -> Void) {
        self.onUpdate = onUpdate
        self.onExit = onExit
    }

    private static let perl = "/usr/bin/perl"
    private static var script: String? { Bundle.main.path(forResource: "mediaremote-adapter", ofType: "pl") }
    private static var framework: String? { Bundle.main.privateFrameworksPath.map { $0 + "/MediaRemoteAdapter.framework" } }
    private static var testClient: String? { Bundle.main.url(forAuxiliaryExecutable: "MediaRemoteAdapterTestClient")?.path }

    // MARK: Listening

    /// Listens until `stop()`. The helper reports changes by itself; nothing polls.
    func start() throws {
        guard let script = Self.script, let framework = Self.framework else { throw CocoaError(.fileNoSuchFile) }
        // The shell waits on a pipe this app holds open: if the app crashes or is force-quit, the pipe
        // closes and the helper is ended too, instead of staying behind.
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "exec 3<&0; ( read -r _ <&3; kill $$ ) >/dev/null 2>&1 & exec 3<&- \(Self.perl) \"$@\" </dev/null", "sh",
                             script, framework, "stream", "--micros", "--debounce=100"]
        let out = Pipe()
        process.standardInput = lifeline
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil } else { self?.received(d) }
        }
        process.terminationHandler = { [onExit, lifeline] _ in
            try? lifeline.fileHandleForWriting.close()
            onExit()
        }
        try process.run()
    }

    func stop() {
        if process.isRunning { process.terminate() }
    }

    private func received(_ d: Data) {
        buffer.append(d)
        while let end = buffer.firstIndex(of: 10) {
            let line = Data(buffer[buffer.startIndex..<end])
            buffer = Data(buffer[(end + 1)...])
            guard let json = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let payload = json["payload"] as? [String: Any] else { continue }
            let isDiff = json["diff"] as? Bool == true
            if !isDiff { info = [:]; setArtwork(nil) }
            for (key, value) in payload {
                if key == "artworkData" { setArtwork(value as? String) } else { info[key] = value is NSNull ? nil : value }
            }
            onUpdate(snapshot())
        }
    }

    private func setArtwork(_ base64: String?) {
        let new = base64.flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) }
        guard new != artwork else { return }
        artwork = new
        artworkVersion += 1
    }

    private func snapshot() -> NowPlayingSnapshot {
        func text(_ k: String) -> String { info[k] as? String ?? "" }
        func number(_ k: String) -> Double? { (info[k] as? NSNumber)?.doubleValue }
        func seconds(_ k: String) -> Double? { number(k).map { $0 / 1_000_000 } }
        var s = NowPlayingSnapshot()
        guard !text("title").isEmpty else { return s }
        let app = text("parentApplicationBundleIdentifier").isEmpty ? text("bundleIdentifier") : text("parentApplicationBundleIdentifier")
        let duration = seconds("durationMicros") ?? 0
        s.track = MusicTrack(id: [app, text("title"), text("artist"), text("album")].joined(separator: "|"),
                             name: text("title"), artist: text("artist"), album: text("album"),
                             duration: duration > 0 && duration < 1_000_000 ? duration : 0)   // live streams can say "endless"
        s.playing = info["playing"] as? Bool ?? false
        s.position = seconds("elapsedTimeMicros") ?? 0
        if let t = seconds("timestampEpochMicros") { s.positionDate = Date(timeIntervalSince1970: t) }
        s.rate = number("playbackRate") ?? 1
        s.shuffling = number("shuffleMode").map { $0 > 1 }   // 1 = off
        s.repeating = number("repeatMode").map { $0 > 1 }
        for c in info["supportedCommands"] as? [[String: Any]] ?? [] {
            if let id = (c["id"] as? NSNumber)?.intValue, c["enabled"] as? Bool == true { s.commands.insert(id) }
        }
        s.artwork = artwork
        s.artworkVersion = artworkVersion
        return s
    }

    // MARK: Single commands

    /// Sends one command to whatever is playing.
    static func send(_ arguments: [String]) {
        Task.detached(priority: .userInitiated) { _ = await run(arguments) }
    }

    /// Whether macOS still lets the adapter work. When nothing is playing it briefly plays silence
    /// itself to find out, so it's asked rarely.
    static func works() async -> Bool {
        guard let testClient else { return true }
        return await run(["test"], testClient: testClient)?.code == 0
    }

    /// The cover macOS has for one app's current song.
    static func cover(bundleID: String, title: String) async -> Data? {
        guard let r = await run(["get", "--bundle-id=\(bundleID)"]), r.code == 0,
              let list = (try? JSONSerialization.jsonObject(with: r.output)) as? [[String: Any]],
              let song = list.first(where: { $0["title"] as? String == title }) else { return nil }
        return (song["artworkData"] as? String).flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) }
    }

    private static func run(_ arguments: [String], testClient: String? = nil) async -> (code: Int32, output: Data)? {
        guard let script, let framework else { return nil }
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process(), out = Pipe()
                p.executableURL = URL(fileURLWithPath: perl)
                p.arguments = [script, framework] + (testClient.map { [$0] } ?? []) + arguments
                p.standardInput = FileHandle.nullDevice
                p.standardOutput = out
                p.standardError = FileHandle.nullDevice
                do { try p.run() } catch { cont.resume(returning: nil); return }
                // Never wait forever for it.
                let limit = DispatchWorkItem { if p.isRunning { p.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 8, execute: limit)
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                limit.cancel()
                cont.resume(returning: (p.terminationStatus, data))
            }
        }
    }
}
