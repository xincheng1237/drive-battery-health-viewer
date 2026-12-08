import Foundation

public enum SystemChargeOverrideState: String, Codable, Sendable {
    case inactive
    case chargingToFull
    case awaitingConfirmation

    public var defersChargeControl: Bool { self != .inactive }
}

/// Tracks explicit system intent separately from this application's override.
/// A lost read cannot revoke a full-charge request we have already observed.
/// No SOC threshold (including 100%) can end it; only an explicit false read.
public struct SystemChargeOverrideTracker {
    public private(set) var state: SystemChargeOverrideState?

    public init() {}

    @discardableResult
    public mutating func observe(temporarilyDisabled: Bool?) -> SystemChargeOverrideState? {
        switch temporarilyDisabled {
        case true?: state = .chargingToFull
        case false?: state = .inactive
        case nil:
            state = state?.defersChargeControl == true ? .awaitingConfirmation : nil
        }
        return state
    }
}

public enum SystemCalibrationState: String, Codable, Sendable {
    case inactive
    case calibrating
    case awaitingConfirmation

    public var defersChargeControl: Bool { self != .inactive }
}

/// A negative gauging notification only ends the reported limit suspension;
/// it cannot establish "calibration completed" or "protection restored".
public struct SystemCalibrationTracker {
    public private(set) var state: SystemCalibrationState?

    public init() {}

    @discardableResult
    public mutating func observe(limitSuspended: Bool?) -> SystemCalibrationState? {
        switch limitSuspended {
        case true?: state = .calibrating
        case false?: state = .inactive
        case nil: state = state?.defersChargeControl == true ? .awaitingConfirmation : nil
        }
        return state
    }
}

public struct PowerUIOverchargeMonitor: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case belowLimitScheduled
        case establishingHold
        case confirmedHolding
        case abnormalChargingPastLimit(String)
        case armedAt100
        case unmanaged
    }

    public private(set) var state: State = .unmanaged
    private var establishingStartedAt: ContinuousClock.Instant?
    private var baselinePercentageAtOrAbove80: Int?
    private var reassertAttempts: Int = 0
    private var engagedChargingStartedAt: ContinuousClock.Instant?

    public init() {}

    public mutating func reset() {
        state = .unmanaged
        establishingStartedAt = nil
        baselinePercentageAtOrAbove80 = nil
        reassertAttempts = 0
        engagedChargingStartedAt = nil
    }

    public mutating func update(
        batteryPercentage: Int,
        isCharging: Bool,
        checkpoint: Int32,
        engaged: Bool,
        managed: Bool,
        didAttemptReassert: Bool = false,
        now: ContinuousClock.Instant = .now
    ) -> State {
        // 100% Boundary
        if batteryPercentage >= 100 {
            establishingStartedAt = nil
            baselinePercentageAtOrAbove80 = nil
            reassertAttempts = 0
            engagedChargingStartedAt = nil
            if checkpoint == 2 && engaged {
                state = .confirmedHolding
                return .confirmedHolding
            } else {
                state = .armedAt100
                return .armedAt100
            }
        }

        // Below 80% limit
        if batteryPercentage < 80 {
            establishingStartedAt = nil
            baselinePercentageAtOrAbove80 = nil
            reassertAttempts = 0
            engagedChargingStartedAt = nil
            state = .belowLimitScheduled
            return .belowLimitScheduled
        }

        // Battery is >= 80% and < 100%
        // Case A: Holding confirmed and current stopped
        if checkpoint == 2 && engaged && !isCharging {
            establishingStartedAt = nil
            baselinePercentageAtOrAbove80 = nil
            reassertAttempts = 0
            engagedChargingStartedAt = nil
            state = .confirmedHolding
            return .confirmedHolding
        }

        // Case B: PowerUI says engaged (checkpoint 2, engaged=1), but hardware reports isCharging == true
        if checkpoint == 2 && engaged && isCharging {
            establishingStartedAt = nil
            baselinePercentageAtOrAbove80 = nil
            reassertAttempts = 0
            if let started = engagedChargingStartedAt {
                if now >= started.advanced(by: .seconds(60)) {
                    let msg = "PowerUI accepted the 80% request, but the battery is still charging past 80%"
                    state = .abnormalChargingPastLimit(msg)
                    return state
                }
            } else {
                engagedChargingStartedAt = now
            }
            state = .establishingHold
            return .establishingHold
        } else {
            engagedChargingStartedAt = nil
        }

        // Case C: Battery is >= 80%, not yet holding
        // If not charging (e.g. on AC but battery paused/idle), not actively overcharging
        if !isCharging {
            establishingStartedAt = nil
            baselinePercentageAtOrAbove80 = nil
            reassertAttempts = 0
            state = managed ? .establishingHold : .unmanaged
            return state
        }

        // Actively charging at >= 80% without confirmed hold
        if establishingStartedAt == nil {
            establishingStartedAt = now
            baselinePercentageAtOrAbove80 = batteryPercentage
            reassertAttempts = didAttemptReassert ? 1 : 0
        } else if didAttemptReassert {
            reassertAttempts += 1
        }

        // Check overcharge conditions:
        // 1. Net battery percentage increased by >= 2% while charging past 80%
        if let base = baselinePercentageAtOrAbove80, (batteryPercentage - base) >= 2 {
            let msg = managed
                ? "PowerUI accepted the 80% request, but the battery is still charging past 80%"
                : "The 80% limit is not managed by PowerUI and the battery is actively charging past 80%"
            state = .abnormalChargingPastLimit(msg)
            return state
        }

        // 2. Over 45 seconds AND >= 2 reassertion attempts without stopping charging
        // (Or 75 seconds timeout if retry backoff prevented multiple attempts)
        if let start = establishingStartedAt {
            if (now >= start.advanced(by: .seconds(45)) && reassertAttempts >= 2) ||
               now >= start.advanced(by: .seconds(75)) {
                let msg = managed
                    ? "PowerUI accepted the 80% request, but the battery is still charging past 80%"
                    : "The 80% limit is not managed by PowerUI and the battery is actively charging past 80%"
                state = .abnormalChargingPastLimit(msg)
                return state
            }
        }

        state = .establishingHold
        return .establishingHold
    }
}

/// Read-only observations of an active policy with no DBHV ownership record.
public enum UnownedPowerUIObservation: String, Codable, Sendable {
    case waitingForSystem
    case pausedAtLimit
}

public struct PowerUIProtectionCoordinator: Sendable {
    public struct Input: Equatable, Sendable {
        public var batteryPercentage: Int
        public var isCharging: Bool?
        public var adapterConnected: Bool
        public var systemAdapterConnected: Bool?
        public var checkpoint: Int32
        public var engaged: Bool
        public var temporarilyDisabled: Bool
        public var calibrationSuspended: Bool
        public var hasOwnership: Bool
        public var ownershipMarkerMissing: Bool
        public var isHoldApplied: Bool
        public var pauseSignalsKnown: Bool
        public var powerUIActive: Bool

        public init(
            batteryPercentage: Int,
            isCharging: Bool?,
            adapterConnected: Bool,
            systemAdapterConnected: Bool?,
            checkpoint: Int32,
            engaged: Bool,
            temporarilyDisabled: Bool = false,
            calibrationSuspended: Bool = false,
            hasOwnership: Bool = true,
            ownershipMarkerMissing: Bool = false,
            isHoldApplied: Bool = false,
            pauseSignalsKnown: Bool = true,
            powerUIActive: Bool = true
        ) {
            self.batteryPercentage = batteryPercentage
            self.isCharging = isCharging
            self.adapterConnected = adapterConnected
            self.systemAdapterConnected = systemAdapterConnected
            self.checkpoint = checkpoint
            self.engaged = engaged
            self.temporarilyDisabled = temporarilyDisabled
            self.calibrationSuspended = calibrationSuspended
            self.hasOwnership = hasOwnership
            self.ownershipMarkerMissing = ownershipMarkerMissing
            self.isHoldApplied = isHoldApplied
            self.pauseSignalsKnown = pauseSignalsKnown
            self.powerUIActive = powerUIActive
        }
    }

    public struct Decision: Equatable, Sendable {
        public var request: PowerUIRequestSchedule.Request?
        public var managed: Bool
        public var holding: Bool
        public var policyConfirmed: Bool
        public var overchargeState: PowerUIOverchargeMonitor.State
        public var errorMessage: String?
        public var unownedObservation: UnownedPowerUIObservation? = nil
    }

    private var schedule = PowerUIRequestSchedule()
    private var overchargeMonitor = PowerUIOverchargeMonitor()

    private var rejectedRequest = false
    private var attemptedRecovery = false
    private var holdObservedAt: ContinuousClock.Instant?
    private var unownedPauseObservedAt: ContinuousClock.Instant?

    public init() {}

    public mutating func reset() {
        rejectedRequest = false
        attemptedRecovery = false
        holdObservedAt = nil
        unownedPauseObservedAt = nil
        schedule = PowerUIRequestSchedule()
        overchargeMonitor.reset()
    }

    public func isManaged(input: Input) -> Bool {
        guard input.hasOwnership, input.pauseSignalsKnown, input.powerUIActive,
              !input.temporarilyDisabled,
              !input.calibrationSuspended else { return false }
        let needsRecovery = PowerUIRequestSchedule.needsCheckpointRecovery(
            checkpoint: input.checkpoint,
            engaged: input.engaged,
            batteryPercentage: input.batteryPercentage
        )
        if needsRecovery { return false }
        return input.checkpoint == 1 || (input.checkpoint == 2 && input.engaged)
    }

    public mutating func record(
        _ request: PowerUIRequestSchedule.Request,
        accepted: Bool,
        observed input: Input,
        now: ContinuousClock.Instant = .now
    ) {
        guard input.adapterConnected, input.systemAdapterConnected == true,
              !input.temporarilyDisabled, !input.calibrationSuspended else {
            reset()
            return
        }
        if (80..<100).contains(input.batteryPercentage), policyConfirmed(input) {
            holdObservedAt = holdObservedAt ?? now
        }
        attemptedRecovery = request == .recover
        rejectedRequest = !accepted
        // Checkpoint 1 is sufficient while charging toward the limit. Once at
        // or above it, only Checkpoint 2 plus actual stopped charging ends retry.
        schedule.record(succeeded: accepted && policyConfirmed(input), now: now)
    }

    private func policyConfirmed(_ input: Input) -> Bool {
        guard input.adapterConnected, input.systemAdapterConnected == true, isManaged(input: input) else {
            return false
        }
        return input.batteryPercentage < 80 ||
            (input.batteryPercentage < 100 && input.isHoldApplied && input.isCharging == false)
    }

    public mutating func evaluate(
        input: Input,
        didAttemptReassert: Bool = false,
        now: ContinuousClock.Instant = .now
    ) -> Decision {
        guard input.adapterConnected, input.systemAdapterConnected == true, input.pauseSignalsKnown,
              !input.temporarilyDisabled, !input.calibrationSuspended else {
            if !input.adapterConnected || input.systemAdapterConnected == false ||
                input.temporarilyDisabled || input.calibrationSuspended {
                reset()
            } else {
                // An unreadable sample must not erase a retry already on backoff.
                holdObservedAt = nil
                unownedPauseObservedAt = nil
                overchargeMonitor.reset()
            }
            return Decision(request: nil, managed: false, holding: false, policyConfirmed: false,
                            overchargeState: .unmanaged, errorMessage: nil)
        }
        let managed = isManaged(input: input)
        // CP1 and CP2 may be Apple's existing policy. While they are active,
        // a missing marker leaves no authority to submit, renew, or reset it.
        let existingUnownedPolicy = input.ownershipMarkerMissing && !input.hasOwnership &&
            input.powerUIActive && (input.checkpoint == 1 || input.checkpoint == 2)
        if existingUnownedPolicy {
            rejectedRequest = false
            if schedule.hasFailed { schedule = PowerUIRequestSchedule() }
        }
        let pausedAtLimit = existingUnownedPolicy && input.checkpoint == 2 &&
            input.engaged && input.isHoldApplied && input.isCharging == false &&
            (80..<100).contains(input.batteryPercentage)
        unownedPauseObservedAt = pausedAtLimit ? (unownedPauseObservedAt ?? now) : nil
        let stableSystemPause = unownedPauseObservedAt.map { $0.duration(to: now) >= .seconds(4) } ?? false
        let overchargeState: PowerUIOverchargeMonitor.State
        if let isCharging = input.isCharging {
            overchargeState = overchargeMonitor.update(
                batteryPercentage: input.batteryPercentage,
                isCharging: isCharging,
                checkpoint: input.checkpoint,
                engaged: input.engaged && managed,
                managed: managed,
                didAttemptReassert: attemptedRecovery || didAttemptReassert,
                now: now
            )
        } else {
            overchargeMonitor.reset()
            overchargeState = .unmanaged
        }
        attemptedRecovery = false
        let error: String?
        let abnormal: Bool
        if case .abnormalChargingPastLimit(let message) = overchargeState {
            error = message
            abnormal = true
        } else {
            abnormal = false
            error = rejectedRequest && !policyConfirmed(input) && input.batteryPercentage < 100
                ? "Native PowerUI 80% engagement failed" : nil
        }
        let request = existingUnownedPolicy ? nil : schedule.request(
            adapterConnected: input.adapterConnected,
            systemAdapterConnected: input.systemAdapterConnected,
            batteryPercentage: input.batteryPercentage,
            managed: managed && !abnormal,
            checkpoint: input.checkpoint,
            engaged: input.engaged,
            now: now
        )
        let verified = !abnormal && policyConfirmed(input)
        if verified && input.batteryPercentage >= 80 {
            holdObservedAt = holdObservedAt ?? now
        } else {
            holdObservedAt = nil
        }
        // Require a second independent battery sample before reporting a hold.
        let holding = holdObservedAt.map { $0.duration(to: now) >= .seconds(4) } ?? false
        let confirmed = holding || (verified && input.batteryPercentage < 80)
        let unownedObservation: UnownedPowerUIObservation? = existingUnownedPolicy && error == nil &&
            (1..<100).contains(input.batteryPercentage) ? (stableSystemPause ? .pausedAtLimit : .waitingForSystem) : nil
        return Decision(request: request, managed: managed && !abnormal,
                        holding: holding, policyConfirmed: confirmed,
                        overchargeState: overchargeState, errorMessage: error, unownedObservation: unownedObservation)
    }
}
