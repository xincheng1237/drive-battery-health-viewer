import ChargeProtectionCore
import CPowerUIBridge
import Darwin
import Foundation
import IOKit
import IOKit.ps

struct BatteryReading {
    let charge: ChargeBatteryReading
    let isCharging: Bool?
    let systemAdapterConnected: Bool?

    var nativeAdapterConfirmed: Bool {
        charge.adapterConnected && systemAdapterConnected == true
    }
}

let chargeStateDirectory = URL(
    fileURLWithPath: "/Library/Application Support/DriveBatteryHealthViewer/ChargeProtection",
    isDirectory: true
)

func readPowerUIOwnershipBaseline() -> PowerUIOwnershipBaseline {
    var status = DBHVPowerUIStatus()
    guard DBHVPowerUIReadStatus(&status) else { return .unknown }
    let gauging = DBHVReadGaugingLimitSuspension()
    if status.temporarily_disabled == 1 || gauging == 1 || status.current_state == 3 {
        return .system
    }
    guard status.temporarily_disabled == 0, gauging == 0 else { return .unknown }
    if status.enabled == 0 && status.current_state == 0 &&
        (status.checkpoint == 0 || status.checkpoint == 10) && status.engaged == 0 {
        return .clean
    }
    if status.enabled == 1 && status.current_state == 1 && status.checkpoint == 5 && status.engaged == 0 {
        return .restoredTopOff
    }
    if status.checkpoint == 10 && status.enabled == 1 { return .system }
    return .other
}

func isTrustedDirectory(_ url: URL, exactMode: mode_t? = nil) -> Bool {
    var information = stat()
    return lstat(url.path, &information) == 0 && information.st_mode & S_IFMT == S_IFDIR &&
        information.st_uid == 0 && information.st_mode & 0o022 == 0 &&
        (exactMode.map { information.st_gid == 0 && information.st_mode & 0o7777 == $0 } ?? true)
}

func isTrustedChargeStateDirectory() -> Bool {
    var directory = chargeStateDirectory
    while directory.path != "/" {
        guard isTrustedDirectory(directory) else { return false }
        directory.deleteLastPathComponent()
    }
    return true
}

func reconcileUpgradeOwnership(_ command: String) throws {
    let upgrade = chargeStateDirectory.appendingPathComponent(".helper-upgrade", isDirectory: true)
    guard isTrustedChargeStateDirectory(), isTrustedDirectory(upgrade, exactMode: 0o700) else {
        throw CocoaError(.fileReadNoPermission)
    }
    let marker = chargeStateDirectory.appendingPathComponent("powerui-owner.json")
    let backup = upgrade.appendingPathComponent("powerui-owner.json")
    try migratePowerUIOwnership(
        marker: marker, backup: backup, preparing: command == "--prepare-upgrade-ownership",
        baseline: readPowerUIOwnershipBaseline
    )
}

func readBattery() -> BatteryReading? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    var properties: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
          let values = properties?.takeRetainedValue() as? [String: Any],
          let charge = values["CurrentCapacity"] as? NSNumber else { return nil }
    let fullyCharged = (values["FullyCharged"] as? NSNumber)?.boolValue ?? false
    let adapterConnected: Bool
    if let adapter = SMC.read("AC-W", size: 1)?.first {
        adapterConnected = adapter > 0 && adapter != 0xFF
    } else if let details = values["AdapterDetails"] as? [String: Any],
              let watts = details["Watts"] as? NSNumber {
        adapterConnected = watts.intValue > 0
    } else {
        adapterConnected = (values["ExternalConnected"] as? NSNumber)?.boolValue ?? false
    }
    return BatteryReading(
        charge: ChargeBatteryReading(percentage: charge.intValue, fullyCharged: fullyCharged, adapterConnected: adapterConnected),
        isCharging: (values["IsCharging"] as? NSNumber)?.boolValue,
        systemAdapterConnected: ((values["AppleRawExternalConnected"] ?? values["ExternalConnected"]) as? NSNumber)?.boolValue
    )
}

func systemPowerSourceType() -> String? {
    guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let type = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() else { return nil }
    return type as String
}

/// Check the adapter again at the bridge's write boundary, independently of battery percentage.
func powerUIExternalPowerConfirmed() -> Bool {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != 0 else { return false }
    defer { IOObjectRelease(service) }
    func read(_ key: String) -> Bool? {
        (IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? NSNumber)?.boolValue
    }
    guard (read("AppleRawExternalConnected") ?? read("ExternalConnected")) == true else { return false }
    if let adapter = SMC.read("AC-W", size: 1)?.first { return adapter > 0 && adapter != 0xFF }
    return systemPowerSourceType() == kIOPSACPowerValue
}

final class ChargeActuator {
    private let chteAllow: [UInt8] = [0, 0, 0, 0]
    private let chteHold: [UInt8] = [1, 0, 0, 0]
    private let legacyAllow: [UInt8] = [0]
    private let legacyHold: [UInt8] = [0x02]
    private let chieConnect: [UInt8] = [0]
    private let chieDisconnect: [UInt8] = [0x08]
    private let hasCHTE: Bool
    private let hasCH0B: Bool
    private let hasCH0C: Bool
    private let hasLegacyPair: Bool
    private let hasCHIE: Bool
    private let powerUIOwnershipURL: URL
    private var legacyHoldCommanded = false
    private let powerUIActuation = NSRecursiveLock()
    private var ownershipPersistenceFailed = false
    let method: ChargeControlMethod

    init(preferPowerUIEighty: Bool, powerUIOwnershipURL: URL) {
        self.powerUIOwnershipURL = powerUIOwnershipURL
        // The known-good helper selected CHTE from key metadata with a short
        // retry window. Requiring a read/write/read-back round trip here is
        // too strict: a valid charge-control key may be write-capable without
        // returning a byte-for-byte mirror of its command. On pre-Tahoe
        // firmware the equivalent adapter-preserving path is CH0B + CH0C.
        let chteSize = Self.keyInfoSizeWithRetry("CHTE", expectedSize: 4)
        let ch0bSize = Self.keyInfoSizeWithRetry("CH0B", expectedSize: 1)
        let ch0cSize = Self.keyInfoSizeWithRetry("CH0C", expectedSize: 1)
        let chieSize = Self.keyInfoSizeWithRetry("CHIE", expectedSize: 1)

        hasCHTE = chteSize == 4
        hasCH0B = ch0bSize == 1
        hasCH0C = ch0cSize == 1
        hasLegacyPair = hasCH0B && hasCH0C
        hasCHIE = chieSize == 1
        if preferPowerUIEighty {
            // This platform is native-80-only. A missing private interface
            // must not turn system maintenance into forced SMC limiting.
            method = DBHVPowerUIOpen() ? .powerUIOptimized80 : .unavailable
        } else {
            method = preferredChargeControlMethod(
                chteSupported: hasCHTE,
                legacyCH0BCH0CSupported: hasLegacyPair,
                chieSupported: hasCHIE
            )
        }

        func describe(_ size: UInt32?) -> String {
            size.map(String.init) ?? "unreadable"
        }
        JSONLineLogger.write(
            "info",
            category: "charge",
            event: "control_probe",
            message: "Control probe: PowerUI80=\(preferPowerUIEighty), CHTE=\(describe(chteSize)), CH0B=\(describe(ch0bSize)), CH0C=\(describe(ch0cSize)), CHIE=\(describe(chieSize)); selected=\(method.rawValue)."
        )
    }

    private func readPowerUIOwnership() -> ChargeProtectionCore.PowerUIOwnershipMarker? {
        switch inspectPowerUIOwnershipFile(at: powerUIOwnershipURL, requireRoot: true) {
        case .owned(let marker):
            return marker
        case .unowned, .corrupted:
            return nil
        }
    }

    private func hasPowerUIOwnership() -> Bool {
        hasOwnedPowerUIState
    }

    var hasOwnedPowerUIState: Bool {
        guard method == .powerUIOptimized80 else { return false }
        powerUIActuation.lock()
        defer { powerUIActuation.unlock() }
        guard !ownershipPersistenceFailed else { return false }
        switch inspectPowerUIOwnershipFile(at: powerUIOwnershipURL, requireRoot: true) {
        case .owned(let marker):
            return marker.leaseState == .activeEighty
        case .unowned, .corrupted:
            return false
        }
    }

    private func writePowerUIOwnership(
        batteryPercentage: Int,
        leaseState: PowerUIOwnershipLeaseState = .activeEighty
    ) -> Bool {
        guard (0...100).contains(batteryPercentage) else { return false }
        do {
            try PowerUIOwnershipStore.write(PowerUIOwnershipMarker(
                leaseState: leaseState, lastKnownBatteryPercentage: batteryPercentage
            ), to: powerUIOwnershipURL)
            return true
        } catch {
            JSONLineLogger.write("error", category: "charge", event: "ownership_write_failed",
                                 message: "Could not persist \(leaseState.rawValue) ownership: \(error)")
            return false
        }
    }

    private func removePowerUIOwnership() -> Bool {
        do {
            try PowerUIOwnershipStore.remove(at: powerUIOwnershipURL)
            return true
        } catch {
            JSONLineLogger.write("error", category: "charge", event: "ownership_remove_failed",
                                 message: "Could not remove the ownership marker: \(error)")
            return false
        }
    }

    private func restorePowerUI(preserveOwnership: Bool) -> Bool {
        switch inspectPowerUIOwnershipFile(at: powerUIOwnershipURL) {
        case .unowned:
            return true
        case .corrupted(let reason):
            JSONLineLogger.write("error", category: "charge", event: "corrupted_ownership_marker",
                                 message: "Cannot restore unverified PowerUI ownership: \(reason)")
            return false
        case .owned(let marker):
            if preserveOwnership && marker.leaseState == .activeEighty { return true }
            let before = readPowerUIOwnershipBaseline()
            switch before {
            case .clean: return removePowerUIOwnership()
            case .system:
                return writePowerUIOwnership(batteryPercentage: marker.lastKnownBatteryPercentage ?? 80,
                                             leaseState: .deferredToSystem)
            case .unknown: return false
            case .restoredTopOff:
                if marker.leaseState == .restoredTopOff { return true }
                guard marker.leaseState == .activeEighty else { return removePowerUIOwnership() }
            case .other:
                guard marker.leaseState == .activeEighty else { return removePowerUIOwnership() }
                guard DBHVPowerUIDisable() else { return false }
            }
            switch readPowerUIOwnershipBaseline() {
            case .clean: return removePowerUIOwnership()
            case .restoredTopOff:
                return writePowerUIOwnership(batteryPercentage: marker.lastKnownBatteryPercentage ?? 80,
                                             leaseState: .restoredTopOff)
            case .system:
                return writePowerUIOwnership(batteryPercentage: marker.lastKnownBatteryPercentage ?? 80,
                                             leaseState: .deferredToSystem)
            case .unknown, .other: return false
            }
        }
    }

    private static func keyInfoSizeWithRetry(_ key: String, expectedSize: UInt32) -> UInt32? {
        var lastSize: UInt32?
        for attempt in 0..<5 {
            if let size = SMC.keyInfoSize(key) {
                lastSize = size
                if size == expectedSize { return size }
                return size
            }
            if attempt < 4 { usleep(100_000) }
        }
        return lastSize
    }

    @discardableResult
    func allowCharging(preserveOwnedPowerUI: Bool = false) -> Bool {
        // The selected adapter-preserving method is authoritative. Other
        // keys are cleaned up on a best-effort basis so a read-only legacy key
        // cannot make an otherwise working CHTE path fail closed.
        var selectedOK: Bool
        switch method {
        case .powerUIOptimized80:
            powerUIActuation.lock()
            defer { powerUIActuation.unlock() }
            selectedOK = restorePowerUI(preserveOwnership: preserveOwnedPowerUI)
            // Legacy writes must not disturb an existing native charging policy.
            guard selectedOK, readPowerUIOwnershipBaseline() == .clean else { return selectedOK }
        case .chte:
            selectedOK = SMC.write("CHTE", value: chteAllow)
        case .legacyCH0BCH0C:
            let ch0bOK = SMC.writeLegacyCommand("CH0B", value: legacyAllow)
            let ch0cOK = ch0bOK && SMC.writeLegacyCommand("CH0C", value: legacyAllow)
            selectedOK = ch0bOK && ch0cOK
        case .chieFallback:
            selectedOK = SMC.write("CHIE", value: chieConnect)
        case .unavailable:
            selectedOK = true
        }

        if method != .chte, hasCHTE { _ = SMC.write("CHTE", value: chteAllow) }
        if method != .legacyCH0BCH0C, hasCH0B {
            _ = SMC.writeLegacyCommand("CH0B", value: legacyAllow)
        }
        if method != .legacyCH0BCH0C, hasCH0C {
            _ = SMC.writeLegacyCommand("CH0C", value: legacyAllow)
        }
        let chieOK = !hasCHIE || SMC.write("CHIE", value: chieConnect)
        let succeeded = selectedOK && chieOK
        if succeeded { legacyHoldCommanded = false }
        return succeeded
    }

    func powerUIInput(
        _ battery: BatteryReading,
        snapshot: DBHVPowerUIStatus?,
        gauging: Int32
    ) -> PowerUIProtectionCoordinator.Input {
        powerUIActuation.lock()
        defer { powerUIActuation.unlock() }
        let inspection = inspectPowerUIOwnershipFile(at: powerUIOwnershipURL)
        let ownsPolicy: Bool
        if case .owned(let marker) = inspection {
            ownsPolicy = !ownershipPersistenceFailed && marker.leaseState == .activeEighty
        } else {
            ownsPolicy = false
        }
        let status = snapshot ?? DBHVPowerUIStatus()
        let readable = snapshot != nil
        return PowerUIProtectionCoordinator.Input(
            batteryPercentage: battery.charge.percentage,
            isCharging: battery.isCharging,
            adapterConnected: battery.charge.adapterConnected,
            systemAdapterConnected: battery.systemAdapterConnected,
            checkpoint: readable ? status.checkpoint : -1,
            engaged: readable && status.engaged == 1,
            temporarilyDisabled: readable && status.temporarily_disabled == 1,
            calibrationSuspended: gauging == 1,
            hasOwnership: ownsPolicy,
            ownershipMarkerMissing: !ownershipPersistenceFailed && inspection == .unowned,
            isHoldApplied: readable && status.checkpoint == 2 && status.engaged == 1,
            pauseSignalsKnown: readable && status.engaged >= 0 && status.current_state != 3 &&
                (status.checkpoint != 10 || (status.enabled == 0 && status.current_state == 0)) &&
                status.temporarily_disabled == 0 && gauging == 0,
            powerUIActive: readable && status.enabled == 1 && status.current_state == 1
        )
    }

    func applyPowerUIRequest(_ request: PowerUIRequestSchedule.Request, input: PowerUIProtectionCoordinator.Input) -> Bool {
        powerUIActuation.lock()
        defer { powerUIActuation.unlock() }
        // A real charging mismatch at Checkpoint 2 needs a fresh bridge request,
        // even though the controller's engagement bit is already set.
        if request == .renew || (input.hasOwnership && input.checkpoint == 2 && input.engaged) {
            return hasPowerUIOwnership() &&
                DBHVPowerUIRefreshEighty(Int32(input.batteryPercentage), powerUIExternalPowerConfirmed)
        }
        return holdCharging(at: input.batteryPercentage)
    }

    @discardableResult
    func holdCharging(at batteryPercentage: Int) -> Bool {
        // The startup restore already clears any adapter-isolation state left
        // by an older helper. Holding a real charge-inhibit key must not touch
        // CHIE again: CHIE is the adapter-disconnect mechanism that causes
        // macOS to publish "no external power" and 0 W.
        switch method {
        case .powerUIOptimized80:
            powerUIActuation.lock()
            defer { powerUIActuation.unlock() }
            do {
                let inspection = inspectPowerUIOwnershipFile(at: powerUIOwnershipURL)
                let accepted = try acquirePowerUIOwnership(
                    inspection: inspection,
                    baseline: readPowerUIOwnershipBaseline(),
                    percentage: batteryPercentage,
                    persist: { try PowerUIOwnershipStore.write($0, to: powerUIOwnershipURL) },
                    retire: { try PowerUIOwnershipStore.remove(at: powerUIOwnershipURL) },
                    engage: { DBHVPowerUIEngageEighty(Int32(batteryPercentage), $0, powerUIExternalPowerConfirmed) },
                    restore: { DBHVPowerUIDisable() }
                )
                if accepted { ownershipPersistenceFailed = false }
                return accepted
            } catch {
                ownershipPersistenceFailed = true
                JSONLineLogger.write("error", category: "charge", event: "ownership_transaction_failed",
                                     message: "Could not complete the PowerUI ownership transaction: \(error)")
                return false
            }
        case .chte: return SMC.write("CHTE", value: chteHold)
        case .legacyCH0BCH0C:
            let ch0bOK = SMC.writeLegacyCommand("CH0B", value: legacyHold)
            let ch0cOK = ch0bOK && SMC.writeLegacyCommand("CH0C", value: legacyHold)
            guard ch0bOK && ch0cOK else {
                _ = SMC.writeLegacyCommand("CH0B", value: legacyAllow)
                _ = SMC.writeLegacyCommand("CH0C", value: legacyAllow)
                legacyHoldCommanded = false
                return false
            }
            legacyHoldCommanded = true
            return true
        case .chieFallback: return SMC.write("CHIE", value: chieDisconnect)
        case .unavailable: return false
        }
    }

    func isHoldApplied() -> Bool {
        switch method {
        case .powerUIOptimized80:
            guard hasPowerUIOwnership() else { return false }
            var snapshot = DBHVPowerUIStatus()
            return DBHVPowerUIReadStatus(&snapshot) &&
                snapshot.temporarily_disabled == 0 && DBHVReadGaugingLimitSuspension() == 0 &&
                snapshot.enabled == 1 && snapshot.current_state == 1 && snapshot.checkpoint == 2 && snapshot.engaged == 1
        case .chte: return SMC.read("CHTE", size: 4) == chteHold
        case .legacyCH0BCH0C: return legacyHoldCommanded
        case .chieFallback: return SMC.read("CHIE", size: 1) == chieDisconnect
        case .unavailable: return false
        }
    }

    func powerUISnapshot() -> DBHVPowerUIStatus? {
        guard method == .powerUIOptimized80 else { return nil }
        var snapshot = DBHVPowerUIStatus()
        return DBHVPowerUIReadStatus(&snapshot) ? snapshot : nil
    }

    func systemTemporaryFullChargeObservation() -> Bool? {
        Self.observedBoolean(powerUISnapshot()?.temporarily_disabled)
    }

    static func observedBoolean(_ value: Int32?) -> Bool? {
        switch value {
        case 1: return true
        case 0: return false
        default: return nil
        }
    }

    func systemCalibrationObservation() -> Bool? {
        guard method == .powerUIOptimized80 else { return nil }
        return Self.observedBoolean(DBHVReadGaugingLimitSuspension())
    }

    /// Keeps an already-owned PowerUI policy alive when AppleSmartBattery
    /// telemetry is temporarily unavailable.
    func maintainPowerUIWithoutBatteryReading() -> (succeeded: Bool, managed: Bool, holding: Bool) {
        guard method == .powerUIOptimized80, hasPowerUIOwnership() else {
            return (false, false, false)
        }
        var snapshot = DBHVPowerUIStatus()
        guard DBHVPowerUIReadStatus(&snapshot),
              snapshot.temporarily_disabled == 0,
              DBHVReadGaugingLimitSuspension() == 0,
              snapshot.enabled == 1,
              snapshot.current_state == 1 else {
            return (false, false, false)
        }
        let holding = snapshot.checkpoint == 2 && snapshot.engaged == 1
        let managed = holding || snapshot.checkpoint == 1
        return (true, managed, holding)
    }
}
