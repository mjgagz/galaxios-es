import Foundation

/// When the iPhone has something to say about the watch. iOS shows these on the watch too.
enum WatchAlert: Equatable {
    case lowBattery(Int), chargeReached(Int)

    static let defaultLowLevel = 20
    static let defaultChargeLevel = 100

    /// Only for the moment it happens, not for every report after it.
    static func of(
        _ old: WatchSnapshot?, _ new: WatchSnapshot,
        lowLevel: Int = defaultLowLevel, chargeLevel: Int = defaultChargeLevel
    ) -> WatchAlert? {
        guard let before = old?.battery, let battery = new.battery else { return nil }
        if new.isCharging { return battery >= chargeLevel && before < chargeLevel ? .chargeReached(chargeLevel) : nil }
        return battery <= lowLevel && before > lowLevel ? .lowBattery(battery) : nil
    }
}
