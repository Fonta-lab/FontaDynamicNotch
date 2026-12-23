import Foundation
import IOKit.ps
import Observation

/// The Mac's battery. Updates only when macOS says something changed; never polls.
@MainActor @Observable
final class BatteryService {
    static let shared = BatteryService()

    /// False on Macs without a battery.
    private(set) var isPresent = false
    /// 0…100.
    private(set) var percent = 100
    /// Connected to power (charging, or full).
    private(set) var isPluggedIn = false

    @ObservationIgnored private var source: CFRunLoopSource?

    private init() {}

    func start() {
        guard source == nil else { return }
        read()
        source = IOPSNotificationCreateRunLoopSource({ _ in
            MainActor.assumeIsolated { BatteryService.shared.read() }   // delivered on the main run loop
        }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    private func read() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        let battery = list.lazy
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }
        let present = battery != nil
        if isPresent != present { isPresent = present }
        guard let battery, let now = battery[kIOPSCurrentCapacityKey] as? Int,
              let full = battery[kIOPSMaxCapacityKey] as? Int, full > 0 else { return }
        let value = min(100, max(0, Int((Double(now) / Double(full) * 100).rounded())))
        let plugged = battery[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        if percent != value { percent = value }
        if isPluggedIn != plugged { isPluggedIn = plugged }
    }
}
