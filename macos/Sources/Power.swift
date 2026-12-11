// Where the power comes from (battery or mains) and whether Low Power Mode is on. The macOS stand-in
// for extension/power.js, which asks UPower and power-profiles-daemon.

import Foundation
import IOKit.ps

final class Power {
    static let changed = Notification.Name("KoiPondPowerChanged")

    private(set) var onBattery = false
    private(set) var lowPower = false
    private var source: CFRunLoopSource?

    init() {
        read()
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<Power>.fromOpaque(context).takeUnretainedValue().read()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            self.source = source
        }
        NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in self?.read() }
    }

    private func read() {
        var battery = false
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() {
            battery = (type as String) == kIOPMBatteryPowerKey
        }
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard battery != onBattery || low != lowPower else { return }
        onBattery = battery
        lowPower = low
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Power.changed, object: self)
        }
    }

    /// Why the settings don't let the pond run right now, or nil if they do.
    func reasonToStop(_ settings: Settings) -> String? {
        if onBattery && !settings.runOnBattery { return "Stopped on battery" }
        if !onBattery && !settings.runPluggedIn { return "Stopped while plugged in" }
        if lowPower && !settings.runInLowPower { return "Stopped in Low Power Mode" }
        return nil
    }

    func fps(_ settings: Settings) -> Int {
        onBattery ? settings.batteryFps : settings.pluggedInFps
    }
}
