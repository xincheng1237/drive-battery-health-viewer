import Foundation

public struct ChargeProtectionStatus: Codable, Equatable, Sendable {
    public static let freshnessWindow: TimeInterval = 60

    /// Age zero is valid. The upper limit is exclusive and future reports
    /// provide no evidence of current state.
    public func isFresh(at now: Date, maximumAge: TimeInterval = freshnessWindow) -> Bool {
        let age = now.timeIntervalSince(timestamp)
        return age >= 0 && age < maximumAge
    }

    public var helperVersion: String
    public var timestamp: Date
    public var installed: Bool
    public var enabled: Bool
    public var fixedLimit: FixedChargeLimit
    public var temporaryFullCharge: Bool
    public var configurationUpdatedAt: Date?
    public var configurationRevision: UUID?
    public var holding: Bool
    public var adapterConnected: Bool?
    public var batteryPercentage: Int?
    public var controlMethod: ChargeControlMethod
    public var lastError: String?
    /// Optional for compatibility with Helpers predating system-menu overrides.
    public var systemChargeOverride: SystemChargeOverrideState?
    public var systemCalibration: SystemCalibrationState?
    /// Native policy acknowledgement, independent of the saved configuration and of reaching 80%.
    public var powerUIPolicyConfirmed: Bool?
    public var unownedPowerUIObservation: UnownedPowerUIObservation?

    public init(
        helperVersion: String,
        timestamp: Date = Date(),
        installed: Bool,
        enabled: Bool,
        fixedLimit: FixedChargeLimit,
        temporaryFullCharge: Bool,
        configurationUpdatedAt: Date? = nil,
        configurationRevision: UUID? = nil,
        holding: Bool,
        adapterConnected: Bool?,
        batteryPercentage: Int?,
        controlMethod: ChargeControlMethod,
        lastError: String? = nil,
        systemChargeOverride: SystemChargeOverrideState? = nil,
        systemCalibration: SystemCalibrationState? = nil,
        powerUIPolicyConfirmed: Bool? = nil,
        unownedPowerUIObservation: UnownedPowerUIObservation? = nil
    ) {
        self.helperVersion = helperVersion
        self.timestamp = timestamp
        self.installed = installed
        self.enabled = enabled
        self.fixedLimit = fixedLimit
        self.temporaryFullCharge = temporaryFullCharge
        self.configurationUpdatedAt = configurationUpdatedAt
        self.configurationRevision = configurationRevision
        self.holding = holding
        self.adapterConnected = adapterConnected
        self.batteryPercentage = batteryPercentage
        self.controlMethod = controlMethod
        self.lastError = lastError
        self.systemChargeOverride = systemChargeOverride
        self.systemCalibration = systemCalibration
        self.powerUIPolicyConfirmed = powerUIPolicyConfirmed
        self.unownedPowerUIObservation = unownedPowerUIObservation
    }
}

/// Share the same freshness and configuration checks across both interfaces.
public func resolvedSystemChargeOverride(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date(),
    maximumStatusAge: TimeInterval = ChargeProtectionStatus.freshnessWindow
) -> SystemChargeOverrideState? {
    matchingSystemControlStatus(configuration: configuration, status: status, now: now,
                                maximumStatusAge: maximumStatusAge)?.systemChargeOverride
}

public func resolvedSystemCalibration(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date(),
    maximumStatusAge: TimeInterval = ChargeProtectionStatus.freshnessWindow
) -> SystemCalibrationState? {
    matchingSystemControlStatus(configuration: configuration, status: status, now: now,
                                maximumStatusAge: maximumStatusAge)?.systemCalibration
}

private func matchingSystemControlStatus(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date,
    maximumStatusAge: TimeInterval
) -> ChargeProtectionStatus? {
    guard configuration.fixedLimit == .eighty,
          let status = matchingAppliedChargeStatus(configuration: configuration, status: status,
                                                  now: now, maximumStatusAge: maximumStatusAge),
          status.controlMethod == .powerUIOptimized80 else { return nil }
    return status
}

/// Match the applied revision, accounting for the on-disk ISO8601 precision.
public func matchingAppliedChargeStatus(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date(),
    maximumStatusAge: TimeInterval = ChargeProtectionStatus.freshnessWindow
) -> ChargeProtectionStatus? {
    guard configuration.enabled else { return nil }
    return matchingChargeConfigurationReport(configuration: configuration, status: status,
                                             now: now, maximumStatusAge: maximumStatusAge)
}

public func matchingChargeConfigurationReport(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date(),
    maximumStatusAge: TimeInterval = ChargeProtectionStatus.freshnessWindow
) -> ChargeProtectionStatus? {
    guard configuration.isValid,
          let status, status.installed, status.enabled == configuration.enabled,
          status.fixedLimit == configuration.fixedLimit,
          let appliedAt = status.configurationUpdatedAt, appliedAt <= now,
          status.configurationRevision == configuration.revision,
          abs(appliedAt.timeIntervalSince(configuration.updatedAt)) < 1,
          status.isFresh(at: now, maximumAge: maximumStatusAge) else { return nil }
    return status
}

public func hasCurrentChargeProtectionReport(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> Bool {
    guard let status = matchingAppliedChargeStatus(configuration: configuration, status: status, now: now) else { return false }
    guard status.controlMethod != .unavailable,
          status.temporaryFullCharge == configuration.temporaryFullCharge else { return false }
    guard status.controlMethod == .powerUIOptimized80 else { return true }
    if configuration.temporaryFullCharge { return true }
    // A known pause is actionable even if the other signal is unknown.
    return status.systemCalibration?.defersChargeControl == true ||
        status.systemChargeOverride?.defersChargeControl == true ||
        (status.powerUIPolicyConfirmed != false &&
         status.systemCalibration == .inactive && status.systemChargeOverride == .inactive)
}

public func currentChargeProtectionError(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> String? {
    guard let message = matchingChargeConfigurationReport(configuration: configuration, status: status, now: now)?
        .lastError?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty else { return nil }
    return message
}

public func confirmsTemporaryFullCharge(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> Bool {
    guard configuration.temporaryFullCharge,
          let report = matchingAppliedChargeStatus(configuration: configuration, status: status, now: now) else { return false }
    return report.temporaryFullCharge && report.lastError == nil && report.controlMethod != .unavailable
}

public func shouldPresentChargeLimitStatusItem(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date(),
    maximumStatusAge: TimeInterval = ChargeProtectionStatus.freshnessWindow
) -> Bool {
    guard configuration.fixedLimit != .oneHundred, !configuration.temporaryFullCharge,
          configuration.managementMode == .softwareAvailable || configuration.managementMode == .softwareManaged,
          let status = matchingAppliedChargeStatus(configuration: configuration, status: status,
                                                  now: now, maximumStatusAge: maximumStatusAge),
          !status.temporaryFullCharge, status.lastError == nil, status.controlMethod != .unavailable,
          status.holding, status.adapterConnected == true,
          let percentage = status.batteryPercentage,
          (configuration.fixedLimit.rawValue...100).contains(percentage),
          status.systemCalibration?.defersChargeControl != true,
          status.systemChargeOverride?.defersChargeControl != true else { return false }
    if status.controlMethod == .powerUIOptimized80 {
        return configuration.fixedLimit == .eighty && status.powerUIPolicyConfirmed != false &&
            status.unownedPowerUIObservation == nil &&
            status.systemCalibration == .inactive &&
            status.systemChargeOverride == .inactive
    }
    return true
}

public enum ChargeLimitHoldPosition: Equatable {
    case atLimit
    case aboveLimit
}

public func resolvedChargeLimitHoldPosition(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> ChargeLimitHoldPosition? {
    guard shouldPresentChargeLimitStatusItem(configuration: configuration, status: status, now: now),
          let percentage = status?.batteryPercentage else { return nil }
    return percentage == configuration.fixedLimit.rawValue ? .atLimit : .aboveLimit
}

/// A fresh report can acknowledge the current configuration before PowerUI
/// reapplies its policy. At 100%, the helper waits for a representable reading.
public func pendingPowerUIPolicyReport(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> ChargeProtectionStatus? {
    guard !configuration.temporaryFullCharge,
          let status = matchingAppliedChargeStatus(configuration: configuration, status: status, now: now),
          status.controlMethod == .powerUIOptimized80, !status.temporaryFullCharge,
          status.powerUIPolicyConfirmed == false, status.lastError == nil,
          status.systemCalibration == .inactive, status.systemChargeOverride == .inactive else { return nil }
    return status
}

public func resolvedUnownedPowerUIObservation(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> UnownedPowerUIObservation? {
    guard configuration.fixedLimit == .eighty,
          let report = pendingPowerUIPolicyReport(configuration: configuration, status: status, now: now),
          report.adapterConnected == true, !report.holding,
          let percentage = report.batteryPercentage, (1..<100).contains(percentage),
          let observation = report.unownedPowerUIObservation else { return nil }
    guard observation != .pausedAtLimit || percentage >= 80 else { return nil }
    return observation
}

/// Menu-bar presentation requires confirmed external power. The system
/// policy resolvers remain available to the main window while on battery.
public func connectedChargeProtectionMenuReport(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> ChargeProtectionStatus? {
    guard configuration.showMenuBarStatus,
          let status = matchingAppliedChargeStatus(configuration: configuration, status: status, now: now),
          status.adapterConnected == true else { return nil }
    return status
}

public func shouldPresentCalibrationStatusItem(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> Bool {
    guard let report = connectedChargeProtectionMenuReport(
        configuration: configuration, status: status, now: now
    ) else { return false }
    return resolvedSystemCalibration(configuration: configuration, status: report, now: now)?
        .defersChargeControl == true
}

/// A separate adapter observation for presentation alongside the system reading.
public func helperReportsConnectedAdapter(
    configuration: ChargeProtectionConfiguration,
    status: ChargeProtectionStatus?,
    now: Date = Date()
) -> Bool {
    guard configuration.enabled, let status, status.installed, status.enabled,
          status.adapterConnected == true else { return false }
    return status.isFresh(at: now)
}
