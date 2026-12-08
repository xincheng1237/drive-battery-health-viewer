import ChargeProtectionCore
import CPowerUIBridge
import Darwin
import Foundation
import IOKit.ps

private let helperVersion = "1.1.2.18"

guard geteuid() == 0 else { exit(HelperExit.invalidArguments.rawValue) }
let command = CommandLine.arguments.dropFirst()
if command.count == 1, let operation = command.first,
   operation == "--prepare-upgrade-ownership" || operation == "--reconcile-upgrade-ownership" {
    do {
        try reconcileUpgradeOwnership(operation)
        exit(HelperExit.success.rawValue)
    } catch {
        fputs("PowerUI ownership upgrade validation failed: \(error)\n", stderr)
        exit(HelperExit.smcUnavailable.rawValue)
    }
}
guard isTrustedChargeStateDirectory(),
      let arguments = HelperArguments(CommandLine.arguments) else { exit(HelperExit.invalidArguments.rawValue) }
JSONLineLogger.fileURL = arguments.logURL

#if !arch(arm64)
JSONLineLogger.write("warning", category: "charge", event: "unsupported_architecture", message: "Charge control is unavailable on Intel Mac.")
exit(HelperExit.success.rawValue)
#endif

guard SMC.start() else {
    JSONLineLogger.write("error", category: "charge", event: "smc_open_failed", message: "Unable to open AppleSMC.")
    exit(HelperExit.smcUnavailable.rawValue)
}
private let currentOSVersion = ProcessInfo.processInfo.operatingSystemVersion
private let usesPowerUIEightyPolicy = ChargeLimitCapabilityPolicy.isPowerUIEightyOnly(
    isAppleSilicon: true,
    operatingSystemVersion: currentOSVersion
)
private let powerUIOwnershipURL = arguments.statusURL
    .deletingLastPathComponent()
    .appendingPathComponent("powerui-owner.json")
private let actuator = ChargeActuator(
    preferPowerUIEighty: usesPowerUIEightyPolicy,
    powerUIOwnershipURL: powerUIOwnershipURL
)

private func attemptNormalChargingRestoration(preserveOwnedPowerUI: Bool = false) -> Bool {
    for _ in 0..<3 {
        if actuator.allowCharging(preserveOwnedPowerUI: preserveOwnedPowerUI) {
            let chie = SMC.read("CHIE", size: 1)?.map { String(format: "%02x", $0) }.joined() ?? "unreadable"
            let acw = SMC.read("AC-W", size: 1)?.map { String(format: "%02x", $0) }.joined() ?? "unreadable"
            JSONLineLogger.write(
                "info",
                category: "charge",
                event: "restore_observation",
                message: "Restore acknowledged; CHIE=\(chie), AC-W=\(acw)."
            )
            return true
        }
        Thread.sleep(forTimeInterval: 0.2)
    }
    return false
}

private func restoreAndExit(_ code: HelperExit, event: String, message: String) -> Never {
    let restored = attemptNormalChargingRestoration()
    JSONLineLogger.write(restored && code == .success ? "info" : "error", category: "charge", event: event, message: restored ? message : "\(message) Normal charging restoration could not be verified after retries.")
    SMC.stop()
    exit(!restored && code == .success ? HelperExit.smcUnavailable.rawValue : code.rawValue)
}

guard actuator.method != .unavailable else {
    restoreAndExit(.success, event: "control_unavailable", message: "No adapter-preserving PowerUI, CHTE, or CH0B/CH0C control path was detected; charging was restored.")
}
guard let initialConfiguration = secureConfiguration(
    at: arguments.configurationURL,
    ownerUID: arguments.ownerUID
) else {
    restoreAndExit(
        .success,
        event: "invalid_configuration",
        message: "Configuration ownership, permissions, or contents were invalid; charging was restored."
    )
}
let preserveSystemFullCharge = !arguments.restoreOnly && initialConfiguration.enabled &&
    initialConfiguration.fixedLimit == .eighty &&
    (actuator.systemTemporaryFullChargeObservation() == true || actuator.systemCalibrationObservation() == true)
// Keep ownership across an unexpected Helper restart. Restore the legacy
// adapter path as usual, while the loop verifies or replaces the native lease.
let preserveOwnedPowerUI = !arguments.restoreOnly && initialConfiguration.enabled &&
    initialConfiguration.fixedLimit == .eighty && !initialConfiguration.temporaryFullCharge &&
    ChargeProtectionAvailability.helperMayControl(
        isAppleSilicon: true, operatingSystemVersion: currentOSVersion, configuration: initialConfiguration
    ) && actuator.hasOwnedPowerUIState
guard preserveSystemFullCharge || attemptNormalChargingRestoration(preserveOwnedPowerUI: preserveOwnedPowerUI) else {
    restoreAndExit(.smcUnavailable, event: "failsafe_restore_failed", message: "The helper could not verify normal charging state and stopped without applying a limit.")
}
if arguments.restoreOnly {
    SMC.stop()
    exit(HelperExit.success.rawValue)
}

if ChargeProtectionAvailability.nativeLimitAvailable(on: currentOSVersion),
   initialConfiguration.managementMode != .softwareManaged {
    JSONLineLogger.write(
        "warning",
        category: "charge",
        event: "system_management_required",
        message: "macOS charge management is preferred; software control was refused until the user explicitly selects software management."
    )
}

let signalQueue = DispatchQueue(label: "com.chengxin.dbhv.charge-helper.signal")
signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
var signalSources: [DispatchSourceSignal] = []
for number in [SIGTERM, SIGINT] {
    let source = DispatchSource.makeSignalSource(signal: number, queue: signalQueue)
    source.setEventHandler {
        DBHVPowerUIRequestAbort()
        let restored = attemptNormalChargingRestoration()
        JSONLineLogger.write(restored ? "warning" : "error", category: "charge", event: "failsafe_signal", message: restored ? "A termination signal triggered fail-safe charging restoration." : "A termination signal triggered fail-safe restoration, but normal charging could not be verified after retries.")
        SMC.stop()
        exit(restored ? 0 : HelperExit.smcUnavailable.rawValue)
    }
    source.resume()
    signalSources.append(source)
}

JSONLineLogger.write(
    "info",
    category: "charge",
    event: "helper_started",
    message: "Charge helper started; control method: \(actuator.method.rawValue)."
)
JSONLineLogger.write(
    "info",
    category: "charge",
    event: "capability_detected",
    message: "Runtime charge-control capability: \(actuator.method.rawValue)."
)
var holdingLimit: FixedChargeLimit?
var lastConfigurationInvalid = false
var wasEnabled = false
var lastBatteryReadFailed = false
var unverifiedBuildWarning = UnverifiedPowerUIBuildWarning()
var lastActuationFailed = false
var lastRestorationFailed = false
var systemOverrideTracker = SystemChargeOverrideTracker()
var systemCalibrationTracker = SystemCalibrationTracker()
var lastReportedSystemPause: String?
private var previousStatus: StatusSnapshot?
let machine = ChargeProtectionStateMachine()
var applicationRemovalMonitor = ApplicationRemovalMonitor()
var powerUICoordinator = PowerUIProtectionCoordinator()
var temporaryFullChargeSession = TemporaryFullChargeSession()

private func deferToSystemIfNeeded(
    configuration: ChargeProtectionConfiguration,
    battery: BatteryReading? = nil,
    snapshot: DBHVPowerUIStatus?,
    gauging: Int32
) -> Bool {
    guard actuator.method == .powerUIOptimized80, configuration.fixedLimit == .eighty else {
        systemOverrideTracker = SystemChargeOverrideTracker()
        systemCalibrationTracker = SystemCalibrationTracker()
        lastReportedSystemPause = nil
        return false
    }
    let override = systemOverrideTracker.observe(
        temporarilyDisabled: ChargeActuator.observedBoolean(snapshot?.temporarily_disabled)
    )
    let calibration = systemCalibrationTracker.observe(
        limitSuspended: ChargeActuator.observedBoolean(gauging)
    )
    guard override?.defersChargeControl == true || calibration?.defersChargeControl == true else {
        if lastReportedSystemPause != nil {
            JSONLineLogger.write("info", category: "charge", event: "system_charging_pause_ended",
                                 message: "The system no longer reports a charging pause; normal policy verification resumes. This is not a claim of calibration completion or restored protection.")
            lastReportedSystemPause = nil
        }
        return false
    }
    powerUICoordinator.reset()
    holdingLimit = nil
    lastActuationFailed = false
    writeSystemChargingPauseStatus(
        helperVersion: helperVersion,
        override: override, calibration: calibration,
        configuration: configuration, battery: battery ?? readBattery(),
        to: arguments.statusURL, previous: &previousStatus,
        lastReported: &lastReportedSystemPause
    )
    return true
}

private func writePowerUIReport(
    configuration: ChargeProtectionConfiguration,
    battery: BatteryReading,
    decision: PowerUIProtectionCoordinator.Decision
) {
    writeStatusIfChanged(ChargeProtectionStatus(
        helperVersion: helperVersion,
        installed: true,
        enabled: configuration.enabled,
        fixedLimit: .eighty,
        temporaryFullCharge: false,
        configurationUpdatedAt: configuration.updatedAt,
        configurationRevision: configuration.revision,
        holding: decision.holding,
        adapterConnected: battery.nativeAdapterConfirmed,
        batteryPercentage: battery.charge.percentage,
        controlMethod: .powerUIOptimized80,
        lastError: decision.errorMessage,
        systemChargeOverride: systemOverrideTracker.state,
        systemCalibration: systemCalibrationTracker.state,
        powerUIPolicyConfirmed: decision.policyConfirmed,
        unownedPowerUIObservation: decision.unownedObservation
    ), to: arguments.statusURL, previous: &previousStatus)
}

// A one-shot strict timer reduces timer coalescing without holding a sleep assertion.
let pollTimer = DispatchSource.makeTimerSource(
    flags: .strict,
    queue: DispatchQueue(label: "com.chengxin.dbhv.charge-helper.poll")
)
let pollWake = DispatchSemaphore(value: 0)
pollTimer.setEventHandler { pollWake.signal() }
pollTimer.resume()

let loopClock = ContinuousClock()
var loopTiming = ChargeHelperTiming()

private func milliseconds(_ duration: Duration) -> Int64 {
    let parts = duration.components
    return parts.seconds * 1_000 + parts.attoseconds / 1_000_000_000_000_000
}

while true {
    let started = loopClock.now
    let uptimeStarted = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
    var waitBeforeNextPoll = true
    defer {
        let workFinished = loopClock.now
        let uptimeWorkFinished = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        if waitBeforeNextPoll {
            pollTimer.schedule(deadline: .now() + .seconds(ChargeHelperTiming.intervalSeconds),
                               leeway: .milliseconds(100))
            pollWake.wait()
        }
        let resumed = loopClock.now
        let work = workFinished - started
        let sleep = resumed - workFinished
        let uptimeResumed = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let uptimeWork = Duration.nanoseconds(uptimeWorkFinished - uptimeStarted)
        let uptimeSleep = Duration.nanoseconds(uptimeResumed - uptimeWorkFinished)
        if loopTiming.shouldWarn(uptimeWork: uptimeWork, uptimeSleep: uptimeSleep, now: resumed) {
            JSONLineLogger.write("warning", category: "charge", event: "helper_loop_delayed",
                                 message: "The charge helper poll was delayed.",
                                 metrics: [
                                     "uptimeWorkMs": milliseconds(uptimeWork),
                                     "uptimeSleepMs": milliseconds(uptimeSleep),
                                     "continuousWorkMs": milliseconds(work),
                                     "continuousSleepMs": milliseconds(sleep),
                                     "suspendedMs": milliseconds(max(.zero, work + sleep - uptimeWork - uptimeSleep))
                                 ])
        }
    }
    if let applicationURL = arguments.applicationURL,
       applicationRemovalMonitor.shouldCleanUp(
           applicationExists: verifiedApplicationExists(at: applicationURL)
       ) {
        cleanUpAfterApplicationRemoval(arguments) { attemptNormalChargingRestoration() }
    }
    guard var configuration = secureConfiguration(at: arguments.configurationURL, ownerUID: arguments.ownerUID) else {
        temporaryFullChargeSession = TemporaryFullChargeSession()
        if holdingLimit != nil || actuator.hasOwnedPowerUIState {
            if actuator.allowCharging() { holdingLimit = nil }
        }
        let fallback = ChargeProtectionConfiguration()
        writeTerminalStatus(
            helperVersion: helperVersion,
            configuration: fallback,
            error: "Unsafe or invalid configuration",
            controlMethod: actuator.method,
            to: arguments.statusURL,
            previous: &previousStatus
        )
        if !lastConfigurationInvalid {
            JSONLineLogger.write("error", category: "charge", event: "invalid_configuration", message: "Configuration ownership, permissions, or contents were invalid; charging was restored.")
            lastConfigurationInvalid = true
        }
        wasEnabled = false
        continue
    }
    if lastConfigurationInvalid {
        JSONLineLogger.write("info", category: "charge", event: "configuration_recovered", message: "A valid charge protection configuration became available again.")
        lastConfigurationInvalid = false
    }
    if ChargeProtectionAvailability.nativeLimitAvailable(on: currentOSVersion),
       configuration.managementMode != .softwareManaged {
        temporaryFullChargeSession = TemporaryFullChargeSession()
        if holdingLimit != nil { _ = actuator.allowCharging(); holdingLimit = nil }
        writeTerminalStatus(
            helperVersion: helperVersion,
            configuration: configuration,
            error: nil,
            controlMethod: actuator.method,
            to: arguments.statusURL,
            previous: &previousStatus
        )
        if wasEnabled {
            JSONLineLogger.write(
                "warning",
                category: "charge",
                event: "system_management_restored",
                message: "Software charging control was stopped because software-managed mode is not authorized."
            )
        }
        wasEnabled = false
        continue
    }
    if !configuration.enabled {
        temporaryFullChargeSession = TemporaryFullChargeSession()
        powerUICoordinator.reset()
        systemOverrideTracker = SystemChargeOverrideTracker()
        systemCalibrationTracker = SystemCalibrationTracker()
        lastReportedSystemPause = nil
        let restorationRequired = holdingLimit != nil || actuator.hasOwnedPowerUIState || actuator.method == .powerUIOptimized80
        let restored = !restorationRequired || actuator.allowCharging()
        if restored { holdingLimit = nil }
        writeTerminalStatus(
            helperVersion: helperVersion,
            configuration: configuration,
            error: restored ? nil : "Unable to restore normal charging",
            controlMethod: actuator.method,
            to: arguments.statusURL,
            previous: &previousStatus
        )
        if wasEnabled {
            JSONLineLogger.write(
                restored ? "info" : "error",
                category: "charge",
                event: restored ? "protection_disabled" : "protection_disable_restore_failed",
                message: restored
                    ? "Charge protection was disabled and normal system charging was restored."
                    : "Charge protection was disabled, but normal charging restoration could not yet be verified; the helper will retry."
            )
        } else if lastRestorationFailed && restored {
            JSONLineLogger.write(
                "info",
                category: "charge",
                event: "protection_disable_restore_recovered",
                message: "Normal charging restoration succeeded after a previous retryable failure."
            )
        }
        lastRestorationFailed = !restored
        wasEnabled = false
        continue
    }
    wasEnabled = true

    let temporaryChargeBattery = configuration.temporaryFullCharge ? readBattery() : nil
    let usingBatteryPower: Bool?
    switch temporaryChargeBattery != nil ? systemPowerSourceType() : nil {
    case kIOPSBatteryPowerValue: usingBatteryPower = true
    case kIOPSACPowerValue: usingBatteryPower = false
    default: usingBatteryPower = nil
    }
    let usesNativePolicy = actuator.method == .powerUIOptimized80 && configuration.fixedLimit == .eighty
    let endedTemporaryCharge = temporaryFullChargeSession.endReason(
        configuration: configuration,
        battery: temporaryChargeBattery?.charge,
        systemAdapterConnected: temporaryChargeBattery?.systemAdapterConnected,
        usingBatteryPower: usingBatteryPower,
        completesBeforeSystemDeferral: usesNativePolicy
    )
    if let endedTemporaryCharge {
        // Ignore a setting changed while sampling. Only the app's flag is
        // saved here; system pauses are checked before any PowerUI actuation.
        guard secureConfiguration(at: arguments.configurationURL, ownerUID: arguments.ownerUID) == configuration else {
            waitBeforeNextPoll = false
            continue
        }
        configuration.endTemporaryFullCharge()
        guard writeConfiguration(configuration, to: arguments.configurationURL, ownerUID: arguments.ownerUID) else {
            JSONLineLogger.write(
                "error",
                category: "charge",
                event: endedTemporaryCharge == .completed ? "configuration_update_failed" : "temporary_full_disconnect_save_failed",
                message: "Could not clear the app’s temporary full charge. The helper will retry."
            )
            continue
        }
        temporaryFullChargeSession = TemporaryFullChargeSession()
        if endedTemporaryCharge == .completed {
            JSONLineLogger.write(
                "info", category: "charge", event: "temporary_full_completed",
                message: "The temporary full charge completed. The saved 80% policy will be reapplied when eligible."
            )
        } else {
            JSONLineLogger.write(
                "info", category: "charge", event: "temporary_full_disconnected",
                message: "The app’s temporary full charge ended after disconnection. The saved charge limit will apply on reconnect."
            )
        }
    }

    // Both system reasons take precedence over telemetry maintenance and
    // control. Unknown reads after a confirmed pause cannot cancel it.
    var snapshot = usesNativePolicy ? actuator.powerUISnapshot() : nil
    var gauging = usesNativePolicy ? DBHVReadGaugingLimitSuspension() : -1
    if deferToSystemIfNeeded(configuration: configuration, battery: temporaryChargeBattery,
                             snapshot: snapshot, gauging: gauging) {
        continue
    }

    guard let battery = temporaryChargeBattery ?? readBattery() else {
        if actuator.method == .powerUIOptimized80,
           configuration.fixedLimit == .eighty,
           !configuration.temporaryFullCharge,
           actuator.hasOwnedPowerUIState {
            let maintenance = actuator.maintainPowerUIWithoutBatteryReading()
            if deferToSystemIfNeeded(configuration: configuration, snapshot: actuator.powerUISnapshot(),
                                     gauging: DBHVReadGaugingLimitSuspension()) {
                continue
            }
            holdingLimit = maintenance.holding ? .eighty : nil
            if !lastBatteryReadFailed {
                JSONLineLogger.write(
                    maintenance.succeeded ? "warning" : "error",
                    category: "charge",
                    event: "battery_read_failed_powerui_maintained",
                    message: maintenance.succeeded
                        ? "Battery telemetry is unavailable; the owned native 80% policy remains managed using the last validated battery reading."
                        : "Battery telemetry is unavailable and the owned native 80% policy could not be verified; recovery will be retried."
                )
                lastBatteryReadFailed = true
            }
            writeStatusIfChanged(ChargeProtectionStatus(
                helperVersion: helperVersion,
                installed: true,
                enabled: configuration.enabled,
                fixedLimit: .eighty,
                temporaryFullCharge: false,
                configurationUpdatedAt: configuration.updatedAt,
                configurationRevision: configuration.revision,
                holding: false,
                adapterConnected: nil,
                batteryPercentage: nil,
                controlMethod: actuator.method,
                lastError: maintenance.succeeded ? nil : "Unable to verify battery telemetry or the native 80% policy",
                systemChargeOverride: systemOverrideTracker.state,
                systemCalibration: systemCalibrationTracker.state,
                powerUIPolicyConfirmed: false
            ), to: arguments.statusURL, previous: &previousStatus)
            continue
        }

        let restorationRequired = holdingLimit != nil || actuator.hasOwnedPowerUIState
        if restorationRequired, actuator.allowCharging() { holdingLimit = nil }
        if !lastBatteryReadFailed {
            JSONLineLogger.write("error", category: "charge", event: "battery_read_failed", message: "The helper could not read the battery; charging was restored.")
            lastBatteryReadFailed = true
        }
        writeStatusIfChanged(ChargeProtectionStatus(
            helperVersion: helperVersion,
            installed: true,
            enabled: configuration.enabled,
            fixedLimit: configuration.fixedLimit,
            temporaryFullCharge: configuration.temporaryFullCharge,
            configurationUpdatedAt: configuration.updatedAt,
            configurationRevision: configuration.revision,
            holding: false,
            adapterConnected: nil,
            batteryPercentage: nil,
            controlMethod: actuator.method,
            lastError: "Unable to read battery"
        ), to: arguments.statusURL, previous: &previousStatus)
        continue
    }
    if lastBatteryReadFailed {
        JSONLineLogger.write(
            "info",
            category: "charge",
            event: "battery_read_recovered",
            message: "Battery telemetry recovered; live charge-protection decisions resumed."
        )
    }
    lastBatteryReadFailed = false
    if actuator.method == .powerUIOptimized80 {
        let build = currentOSBuildVersion()
        let warningBuild = unverifiedBuildWarning.observe(build)
        guard let build, isVerifiedPowerUIMacOSBuild(build) else {
            _ = actuator.allowCharging()
            holdingLimit = nil
            let errMessage = "Native PowerUI 80% control is not verified on macOS build \(build ?? "unknown")"
            if warningBuild != nil {
                JSONLineLogger.write("warning", category: "charge", event: "unverified_macos_build", message: errMessage)
            }
            writeStatusIfChanged(ChargeProtectionStatus(
                helperVersion: helperVersion,
                installed: true,
                enabled: configuration.enabled,
                fixedLimit: configuration.fixedLimit,
                temporaryFullCharge: configuration.temporaryFullCharge,
                configurationUpdatedAt: configuration.updatedAt,
                configurationRevision: configuration.revision,
                holding: false,
                adapterConnected: battery.nativeAdapterConfirmed,
                batteryPercentage: battery.charge.percentage,
                controlMethod: actuator.method,
                lastError: errMessage
            ), to: arguments.statusURL, previous: &previousStatus)
            continue
        }

        if configuration.fixedLimit != .eighty {
            powerUICoordinator.reset()
            _ = actuator.allowCharging()
            holdingLimit = nil
            writeStatusIfChanged(ChargeProtectionStatus(
                helperVersion: helperVersion,
                installed: true,
                enabled: configuration.enabled,
                fixedLimit: configuration.fixedLimit,
                temporaryFullCharge: configuration.temporaryFullCharge,
                configurationUpdatedAt: configuration.updatedAt,
                configurationRevision: configuration.revision,
                holding: false,
                adapterConnected: battery.nativeAdapterConfirmed,
                batteryPercentage: battery.charge.percentage,
                controlMethod: actuator.method,
                lastError: "macOS 15.8 supports only the native 80% charge limit"
            ), to: arguments.statusURL, previous: &previousStatus)
            continue
        }

        if endedTemporaryCharge == .completed {
            powerUICoordinator.reset()
            _ = actuator.allowCharging()
            holdingLimit = nil
            snapshot = actuator.powerUISnapshot()
            gauging = DBHVReadGaugingLimitSuspension()
            if deferToSystemIfNeeded(configuration: configuration, battery: battery,
                                     snapshot: snapshot, gauging: gauging) {
                continue
            }
        } else if configuration.temporaryFullCharge {
            powerUICoordinator.reset()
            let restored = actuator.allowCharging()
            holdingLimit = nil
            writeStatusIfChanged(ChargeProtectionStatus(
                helperVersion: helperVersion,
                installed: true,
                enabled: true,
                fixedLimit: .eighty,
                temporaryFullCharge: true,
                configurationUpdatedAt: configuration.updatedAt,
                configurationRevision: configuration.revision,
                holding: false,
                adapterConnected: battery.nativeAdapterConfirmed,
                batteryPercentage: battery.charge.percentage,
                controlMethod: actuator.method,
                lastError: restored ? nil : "Unable to restore charging for the temporary full charge"
            ), to: arguments.statusURL, previous: &previousStatus)
            continue
        }

        var observedBattery = battery
        let input = actuator.powerUIInput(battery, snapshot: snapshot, gauging: gauging)
        var decision = powerUICoordinator.evaluate(input: input)
        if let request = decision.request {
            writePowerUIReport(
                configuration: configuration, battery: battery, decision: decision
            )
            let accepted = actuator.applyPowerUIRequest(request, input: input)
            guard let freshBattery = readBattery() else {
                powerUICoordinator.record(request, accepted: false, observed: input)
                continue
            }
            let freshSnapshot = actuator.powerUISnapshot()
            let freshGauging = DBHVReadGaugingLimitSuspension()
            if deferToSystemIfNeeded(configuration: configuration, battery: freshBattery,
                                     snapshot: freshSnapshot, gauging: freshGauging) {
                continue
            }
            observedBattery = freshBattery
            let freshInput = actuator.powerUIInput(freshBattery, snapshot: freshSnapshot, gauging: freshGauging)
            powerUICoordinator.record(request, accepted: accepted, observed: freshInput)
            decision = powerUICoordinator.evaluate(input: freshInput)
        }
        if let error = decision.errorMessage, !lastActuationFailed {
            JSONLineLogger.write("error", category: "charge", event: "powerui_recovery_failed", message: error)
            lastActuationFailed = true
        } else if decision.errorMessage == nil && lastActuationFailed {
            if decision.policyConfirmed {
                JSONLineLogger.write("info", category: "charge", event: "powerui_engaged",
                                     message: "The native 80% policy was confirmed after recovery.")
            }
            lastActuationFailed = false
        }
        if let observation = decision.unownedObservation, observation != previousStatus?.unownedPowerUIObservation {
            JSONLineLogger.write("info", category: "charge", event: "powerui_system_policy_observed",
                                 message: "Observed an existing PowerUI policy without a DBHV ownership marker: \(observation.rawValue).")
        }
        holdingLimit = decision.holding ? .eighty : nil
        writePowerUIReport(
            configuration: configuration, battery: observedBattery, decision: decision
        )
        continue
    }

    let decision = machine.decide(
        configuration: configuration,
        battery: battery.charge,
        holdingLimit: holdingLimit
    )
    var actuationSucceeded = true
    switch decision.actuation {
    case .allowCharging: actuationSucceeded = actuator.allowCharging()
    case .holdCharging: actuationSucceeded = actuator.holdCharging(at: battery.charge.percentage)
    case .unchanged:
        if decision.holdingAfterDecision && !actuator.isHoldApplied() {
            actuationSucceeded = actuator.holdCharging(at: battery.charge.percentage)
        }
    }
    if !actuationSucceeded {
        _ = actuator.allowCharging()
        holdingLimit = nil
        if !lastActuationFailed {
            JSONLineLogger.write("error", category: "charge", event: "smc_write_failed", message: "An SMC write or verification failed; fail-safe charging was restored.")
            lastActuationFailed = true
        }
    } else {
        lastActuationFailed = false
        holdingLimit = decision.holdingAfterDecision ? configuration.fixedLimit : nil
        switch decision.event {
        case .beganHolding:
            JSONLineLogger.write("info", category: "charge", event: "limit_reached", message: "The fixed charge limit was reached and charging was paused.")
        case .resumedBelowLimit:
            JSONLineLogger.write("info", category: "charge", event: "below_limit_resumed", message: "Battery level fell below the fixed limit and charging resumed.")
        case .resumedAfterLimitIncrease:
            JSONLineLogger.write("info", category: "charge", event: "limit_increased_resumed", message: "The fixed charge limit was raised and charging resumed toward the new target.")
        case .temporaryFullCompleted:
            configuration.temporaryFullCharge = false
            configuration.renewRevision()
            if !writeConfiguration(configuration, to: arguments.configurationURL, ownerUID: arguments.ownerUID) {
                restoreAndExit(
                    .unsafeConfiguration,
                    event: "configuration_update_failed",
                    message: "The completed temporary override could not be saved; charging was restored."
                )
            } else {
                JSONLineLogger.write("info", category: "charge", event: "temporary_full_completed", message: "The temporary full charge completed and the fixed limit was restored.")
            }
        case .disabledRestored:
            JSONLineLogger.write("info", category: "charge", event: "protection_disabled", message: "Charge protection was disabled and normal charging was restored.")
        case .adapterDisconnectedRestored, .none:
            break
        }
    }

    writeStatusIfChanged(ChargeProtectionStatus(
        helperVersion: helperVersion,
        installed: true,
        enabled: configuration.enabled,
        fixedLimit: configuration.fixedLimit,
        temporaryFullCharge: decision.temporaryFullChargeAfterDecision,
        configurationUpdatedAt: configuration.updatedAt,
        configurationRevision: configuration.revision,
        holding: holdingLimit != nil,
        adapterConnected: battery.charge.adapterConnected,
        batteryPercentage: battery.charge.percentage,
        controlMethod: actuator.method,
        lastError: actuationSucceeded ? nil : "SMC write verification failed"
    ), to: arguments.statusURL, previous: &previousStatus)
}
