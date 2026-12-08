import ChargeProtectionCore
import Darwin
import Foundation

struct HelperArguments {
    let configurationURL: URL
    let statusURL: URL
    let logURL: URL
    let ownerUID: uid_t
    let applicationURL: URL?
    let restoreOnly: Bool

    init?(_ arguments: [String]) {
        var values: [String: String] = [:]
        var restoreOnly = false
        var index = 1
        while index < arguments.count {
            if arguments[index] == "--restore-only" {
                restoreOnly = true
                index += 1
            } else if index + 1 < arguments.count {
                values[arguments[index]] = arguments[index + 1]
                index += 2
            } else {
                return nil
            }
        }
        guard let configuration = values["--config"], configuration.hasPrefix("/Users/"),
              let status = values["--status"], status == chargeStateDirectory.appendingPathComponent("status.json").path,
              let log = values["--log"], log == "/Library/Logs/DriveBatteryHealthViewer/charge-helper.jsonl",
              let ownerText = values["--owner-uid"], let owner = uid_t(ownerText), owner >= 500 else { return nil }
        let application = values["--application"]
        guard restoreOnly || (application?.hasPrefix("/") == true && application?.hasSuffix(".app") == true) else { return nil }
        configurationURL = URL(fileURLWithPath: configuration).standardizedFileURL
        statusURL = URL(fileURLWithPath: status).standardizedFileURL
        logURL = URL(fileURLWithPath: log).standardizedFileURL
        ownerUID = owner
        applicationURL = application.map { URL(fileURLWithPath: $0).standardizedFileURL }
        self.restoreOnly = restoreOnly
    }
}

enum InstalledComponents {
    static let helperIdentifier = "com.chengxin.drivebatteryhealthviewer.chargehelper"
    static let agentIdentifier = "com.chengxin.drivebatteryhealthviewer.chargelimitagent"
    static let helperURL = URL(fileURLWithPath: "/Library/PrivilegedHelperTools/\(helperIdentifier)")
    static let daemonURL = URL(fileURLWithPath: "/Library/LaunchDaemons/\(helperIdentifier).plist")
}

func verifiedApplicationExists(at url: URL) -> Bool {
    var information = stat()
    guard lstat(url.path, &information) == 0,
          (information.st_mode & S_IFMT) == S_IFDIR else { return false }
    let infoURL = url.appendingPathComponent("Contents/Info.plist")
    guard let dictionary = NSDictionary(contentsOf: infoURL),
          dictionary["CFBundleIdentifier"] as? String == "com.chengxin.drive-battery-health-viewer" else { return false }
    return true
}

@discardableResult
func runLaunchctl(_ arguments: [String]) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    } catch { return 127 }
}

@discardableResult
func stopAgentProcess(ownerUID: uid_t) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
    process.arguments = ["-x", "-u", String(ownerUID), "DriveBatteryChargeLimitAgent"]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    } catch { return 127 }
}

func removeKnownItem(_ url: URL) {
    guard url.path.hasPrefix("/Library/") || url.path.hasPrefix("/Users/") else { return }
    try? FileManager.default.removeItem(at: url)
}

func cleanUpAfterApplicationRemoval(
    _ arguments: HelperArguments,
    restoreCharging: () -> Bool
) -> Never {
    let restored = restoreCharging()
    JSONLineLogger.write(
        restored ? "warning" : "error",
        category: "charge",
        event: "application_removed_cleanup",
        message: restored
            ? "The application was removed; normal charging was restored and installed components are being removed."
            : "The application was removed; installed components are being removed, but normal charging could not be verified."
    )
    let ownerHome = arguments.configurationURL
        .deletingLastPathComponent() // ChargeProtection
        .deletingLastPathComponent() // DriveBatteryHealthViewer
        .deletingLastPathComponent() // Application Support
        .deletingLastPathComponent() // Library
        .deletingLastPathComponent() // user home
    let agentDirectory = ownerHome.appendingPathComponent(
        "Library/Application Support/DriveBatteryHealthViewer/ChargeLimitAgent",
        isDirectory: true
    )
    let launchAgent = ownerHome.appendingPathComponent(
        "Library/LaunchAgents/\(InstalledComponents.agentIdentifier).plist"
    )
    let appIdentifier = "com.chengxin.drive-battery-health-viewer"
    let userCleanupURLs = [
        ownerHome.appendingPathComponent("Library/Logs/DriveBatteryHealthViewer", isDirectory: true),
        ownerHome.appendingPathComponent("Library/Caches/\(appIdentifier)", isDirectory: true),
        ownerHome.appendingPathComponent("Library/HTTPStorages/\(appIdentifier)", isDirectory: true),
        ownerHome.appendingPathComponent("Library/Saved Application State/\(appIdentifier).savedState", isDirectory: true),
        ownerHome.appendingPathComponent("Library/Preferences/\(appIdentifier).plist")
    ]
    _ = runLaunchctl(["bootout", "gui/\(arguments.ownerUID)/\(InstalledComponents.agentIdentifier)"])
    _ = stopAgentProcess(ownerUID: arguments.ownerUID)
    removeKnownItem(launchAgent)
    removeKnownItem(agentDirectory)
    removeKnownItem(arguments.configurationURL.deletingLastPathComponent())
    for url in userCleanupURLs { removeKnownItem(url) }
    removeKnownItem(arguments.statusURL.deletingLastPathComponent())
    removeKnownItem(arguments.logURL.deletingLastPathComponent())
    removeKnownItem(InstalledComponents.daemonURL)
    removeKnownItem(InstalledComponents.helperURL)
    SMC.stop()
    // Unregister the in-memory launchd job as the final step. Removing only
    // its plist/binary would leave a failed job record until logout/reboot.
    _ = runLaunchctl(["bootout", "system/\(InstalledComponents.helperIdentifier)"])
    exit(HelperExit.success.rawValue)
}

func secureConfiguration(at url: URL, ownerUID: uid_t) -> ChargeProtectionConfiguration? {
    let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard descriptor >= 0 else { return nil }
    let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    defer { try? file.close() }
    var information = stat()
    guard fstat(descriptor, &information) == 0,
          (information.st_mode & S_IFMT) == S_IFREG,
          information.st_uid == ownerUID,
          information.st_mode & 0o022 == 0,
          let data = try? file.readToEnd(),
          let configuration = try? JSONDecoder.chargeProtection.decode(ChargeProtectionConfiguration.self, from: data),
          configuration.isValid else { return nil }
    return configuration
}

func writeConfiguration(
    _ configuration: ChargeProtectionConfiguration,
    to url: URL,
    ownerUID: uid_t
) -> Bool {
    do {
        let data = try JSONEncoder.chargeProtection.encode(configuration)
        try SecureAtomicFile.write(data, to: url, mode: 0o600, owner: (ownerUID, gid_t.max))
        return true
    } catch {
        return false
    }
}

struct StatusSnapshot: Equatable {
    let helperVersion: String
    let installed: Bool
    let enabled: Bool
    let fixedLimit: FixedChargeLimit
    let temporaryFullCharge: Bool
    let configurationUpdatedAt: Date?
    let configurationRevision: UUID?
    let holding: Bool
    let adapterConnected: Bool?
    let batteryPercentage: Int?
    let controlMethod: ChargeControlMethod
    let lastError: String?
    let systemChargeOverride: SystemChargeOverrideState?
    let systemCalibration: SystemCalibrationState?
    let powerUIPolicyConfirmed: Bool?
    let unownedPowerUIObservation: UnownedPowerUIObservation?
    /// Keep the adapter observation fresh even when no charge-control state
    /// changes. This status file is tiny and is overwritten atomically; a
    /// ten-second heartbeat avoids both stale UI state and high-frequency I/O.
    let heartbeatBucket: Int

    init(_ status: ChargeProtectionStatus) {
        helperVersion = status.helperVersion
        installed = status.installed
        enabled = status.enabled
        fixedLimit = status.fixedLimit
        temporaryFullCharge = status.temporaryFullCharge
        configurationUpdatedAt = status.configurationUpdatedAt
        configurationRevision = status.configurationRevision
        holding = status.holding
        adapterConnected = status.adapterConnected
        batteryPercentage = status.batteryPercentage
        controlMethod = status.controlMethod
        lastError = status.lastError
        systemChargeOverride = status.systemChargeOverride
        systemCalibration = status.systemCalibration
        powerUIPolicyConfirmed = status.powerUIPolicyConfirmed
        unownedPowerUIObservation = status.unownedPowerUIObservation
        heartbeatBucket = ChargeHelperTiming.heartbeatBucket(at: status.timestamp)
    }
}

func writeStatusIfChanged(
    _ status: ChargeProtectionStatus,
    to url: URL,
    previous: inout StatusSnapshot?
) {
    let snapshot = StatusSnapshot(status)
    guard snapshot != previous else { return }
    do {
        let data = try JSONEncoder.chargeProtection.encode(status)
        try SecureAtomicFile.write(data, to: url, mode: 0o644, owner: (0, 0))
        previous = snapshot
    } catch {
        JSONLineLogger.write("error", category: "charge", event: "status_write_failed", message: "Unable to write helper status.")
    }
}

func writeSystemChargingPauseStatus(
    helperVersion: String,
    override: SystemChargeOverrideState?,
    calibration: SystemCalibrationState?,
    configuration: ChargeProtectionConfiguration,
    battery: BatteryReading?,
    to url: URL,
    previous: inout StatusSnapshot?,
    lastReported: inout String?
) {
    let reason: String
    if let calibration, calibration.defersChargeControl {
        reason = "calibration:\(calibration.rawValue)"
    } else {
        reason = "system-full:\(override?.rawValue ?? "unknown")"
    }
    if reason != lastReported {
        JSONLineLogger.write(
            "info", category: "charge", event: "system_charging_pause",
            message: "System charging pause: \(reason); configured limit retained; engagement and renewal deferred."
        )
    }
    lastReported = reason
    writeStatusIfChanged(ChargeProtectionStatus(
        helperVersion: helperVersion,
        installed: true,
        enabled: configuration.enabled,
        fixedLimit: configuration.fixedLimit,
        temporaryFullCharge: configuration.temporaryFullCharge,
        configurationUpdatedAt: configuration.updatedAt,
        configurationRevision: configuration.revision,
        holding: false,
        adapterConnected: battery?.nativeAdapterConfirmed,
        batteryPercentage: battery?.charge.percentage,
        controlMethod: .powerUIOptimized80,
        systemChargeOverride: override,
        systemCalibration: calibration
    ), to: url, previous: &previous)
}

func writeTerminalStatus(
    helperVersion: String,
    configuration: ChargeProtectionConfiguration,
    error: String?,
    controlMethod: ChargeControlMethod,
    to url: URL,
    previous: inout StatusSnapshot?
) {
    writeStatusIfChanged(ChargeProtectionStatus(
        helperVersion: helperVersion,
        installed: true,
        enabled: false,
        fixedLimit: configuration.fixedLimit,
        temporaryFullCharge: false,
        configurationUpdatedAt: configuration.updatedAt,
        configurationRevision: configuration.revision,
        holding: false,
        adapterConnected: nil,
        batteryPercentage: nil,
        controlMethod: controlMethod,
        lastError: error
    ), to: url, previous: &previous)
}
