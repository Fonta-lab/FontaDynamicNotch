import AppKit

struct PlayerSnapshot: Sendable {
    var state: PlayerState
    var position: Double
    var shuffling: Bool
    var repeating: Bool
    var track: MusicTrack?
}

/// A music app controlled with AppleScript.
struct ScriptedApp: Sendable {
    let name: String
    let bundleID: String
    /// Posted by the app whenever playback changes.
    let changeNotification: String
    let readState: String
    let parseState: @Sendable (NSAppleEventDescriptor) -> PlayerSnapshot
    let previous: String
    let setShuffle: @Sendable (Bool) -> String
    let setRepeat: @Sendable (Bool) -> String

    var readPosition: String { "tell application \"\(name)\" to player position" }

    var isRunning: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains { !$0.isTerminated }
    }
}

enum PlayerScriptError: Error, Sendable {
    case notRunning
    case permissionDenied
    case failed(String)
}

/// Runs AppleScript on one serial background queue (NSAppleScript is not thread-safe). Every run
/// checks first that the app is running, because `tell application` would launch it.
final class PlayerScripting: @unchecked Sendable {
    /// Shared by all players, so two scripts never run at the same time.
    private static let queue = DispatchQueue(label: "com.fonta.dynamicnotch.player-script", qos: .userInitiated)

    private let app: ScriptedApp
    private var compiled: [String: NSAppleScript] = [:]   // only touched on `queue`

    init(app: ScriptedApp) { self.app = app }

    func run<T: Sendable>(_ source: String, cache: Bool = true,
                          parse: @escaping @Sendable (NSAppleEventDescriptor) -> T) async -> Result<T, PlayerScriptError> {
        await withCheckedContinuation { cont in
            Self.queue.async {
                cont.resume(returning: self.runOnQueue(source, cache: cache, parse: parse))
            }
        }
    }

    func command(_ source: String, cache: Bool = true) async -> Result<Void, PlayerScriptError> {
        await run(source, cache: cache) { _ in () }
    }

    private func runOnQueue<T>(_ source: String, cache: Bool, parse: (NSAppleEventDescriptor) -> T) -> Result<T, PlayerScriptError> {
        guard app.isRunning else { return .failure(.notRunning) }
        let script: NSAppleScript
        if cache, let s = compiled[source] {
            script = s
        } else {
            guard let s = NSAppleScript(source: source) else { return .failure(.failed("could not create script")) }
            var err: NSDictionary?
            s.compileAndReturnError(&err)
            if let err { return .failure(Self.error(from: err)) }
            if cache { compiled[source] = s }
            script = s
        }
        var err: NSDictionary?
        let result = script.executeAndReturnError(&err)
        if let err { return .failure(Self.error(from: err)) }
        return .success(parse(result))
    }

    private static func error(from dict: NSDictionary) -> PlayerScriptError {
        let code = (dict[NSAppleScript.errorNumber] as? Int) ?? 0
        switch code {
        case -1743, -1744: return .permissionDenied
        case -600, -609: return .notRunning
        default: return .failed("\(dict[NSAppleScript.errorMessage] ?? "error") (\(code))")
        }
    }
}
