import ChargeProtectionCore
import Foundation
import Testing
@testable import DriveBatteryChargeLimitAgent
@testable import DriveBatteryHealthViewer

struct UnownedPowerUIObservationTests {
    private func input(checkpoint: Int32, percentage: Int, charging: Bool?) -> PowerUIProtectionCoordinator.Input {
        .init(batteryPercentage: percentage, isCharging: charging, adapterConnected: true,
              systemAdapterConnected: true, checkpoint: checkpoint, engaged: checkpoint == 2,
              hasOwnership: false, ownershipMarkerMissing: true,
              isHoldApplied: checkpoint == 2, powerUIActive: checkpoint != 0)
    }

    @Test func existingSystemPolicyPausesAt80ThenAllowsANewRequestAfterRelease() {
        let start = ContinuousClock.now
        var coordinator = PowerUIProtectionCoordinator()
        let clean = input(checkpoint: 0, percentage: 30, charging: true)
        #expect(coordinator.evaluate(input: clean, now: start).request == .recover)
        coordinator.record(.recover, accepted: false, observed: clean, now: start)
        #expect(coordinator.evaluate(input: clean, now: start).errorMessage != nil)

        let charging = coordinator.evaluate(input: input(checkpoint: 1, percentage: 30, charging: true),
                                            now: start.advanced(by: .seconds(5)))
        #expect(charging.unownedObservation == .waitingForSystem)
        #expect(charging.request == nil && charging.errorMessage == nil && !charging.policyConfirmed)

        var atLimit = input(checkpoint: 2, percentage: 80, charging: false)
        let first = coordinator.evaluate(input: atLimit, now: start.advanced(by: .seconds(2500)))
        #expect(first.unownedObservation == .waitingForSystem)
        let paused = coordinator.evaluate(input: atLimit, now: start.advanced(by: .seconds(2505)))
        #expect(paused.unownedObservation == .pausedAtLimit)
        #expect(paused.request == nil && paused.errorMessage == nil && !paused.holding && !paused.policyConfirmed)

        let released = input(checkpoint: 0, percentage: 80, charging: true)
        #expect(coordinator.evaluate(input: released, now: start.advanced(by: .seconds(2506))).request == .recover)
        atLimit.hasOwnership = true
        atLimit.ownershipMarkerMissing = false
        coordinator.record(.recover, accepted: true, observed: atLimit, now: start.advanced(by: .seconds(2506)))
        let confirmed = coordinator.evaluate(input: atLimit, now: start.advanced(by: .seconds(2511)))
        #expect(confirmed.unownedObservation == nil && confirmed.holding && confirmed.policyConfirmed)
    }

    @Test func unownedPauseNeedsFreshAndConsistentReadings() {
        let start = ContinuousClock.now
        let paused = input(checkpoint: 2, percentage: 80, charging: false)
        for change: (inout PowerUIProtectionCoordinator.Input) -> Void in [
            { $0.systemAdapterConnected = nil },
            { $0.adapterConnected = false },
            { $0.pauseSignalsKnown = false },
            { $0.temporarilyDisabled = true },
            { $0.calibrationSuspended = true },
            { $0.batteryPercentage = 100 },
            { $0.isCharging = nil },
            { $0.isCharging = true }
        ] {
            var coordinator = PowerUIProtectionCoordinator()
            _ = coordinator.evaluate(input: paused, now: start)
            #expect(coordinator.evaluate(input: paused, now: start.advanced(by: .seconds(5))).unownedObservation == .pausedAtLimit)
            var changed = paused
            change(&changed)
            let result = coordinator.evaluate(input: changed, now: start.advanced(by: .seconds(10)))
            #expect(result.unownedObservation != .pausedAtLimit && !result.policyConfirmed)
            #expect(coordinator.evaluate(input: paused, now: start.advanced(by: .seconds(11))).unownedObservation != .pausedAtLimit)
        }
    }

    @Test func stillWarnsIfSystemKeepsChargingPastTheLimit() {
        let start = ContinuousClock.now
        var coordinator = PowerUIProtectionCoordinator()
        _ = coordinator.evaluate(input: input(checkpoint: 2, percentage: 80, charging: true), now: start)
        let over = coordinator.evaluate(input: input(checkpoint: 2, percentage: 82, charging: true),
                                        now: start.advanced(by: .seconds(20)))
        #expect(over.errorMessage != nil && over.unownedObservation == nil)
        #expect(over.request == nil && !over.policyConfirmed)
    }

    @Test func unreadableMarkerDoesNotMasqueradeAsSystemPause() {
        let start = ContinuousClock.now
        var coordinator = PowerUIProtectionCoordinator()
        var state = input(checkpoint: 2, percentage: 80, charging: false)
        state.ownershipMarkerMissing = false
        coordinator.record(.recover, accepted: false, observed: state, now: start)
        let result = coordinator.evaluate(input: state, now: start.advanced(by: .seconds(5)))
        #expect(result.errorMessage != nil && result.unownedObservation == nil)
    }

    @Test func observationIsNeverAConfirmedAppLimitAndDoesNotHideOtherErrors() throws {
        let now = Date()
        var config = ChargeProtectionConfiguration(enabled: true, fixedLimit: .eighty, updatedAt: now)
        var report = ChargeProtectionStatus(
            helperVersion: "test", timestamp: now, installed: true, enabled: true, fixedLimit: .eighty,
            temporaryFullCharge: false, configurationUpdatedAt: now, configurationRevision: config.revision,
            holding: false, adapterConnected: true, batteryPercentage: 80, controlMethod: .powerUIOptimized80,
            systemChargeOverride: .inactive, systemCalibration: .inactive,
            powerUIPolicyConfirmed: false, unownedPowerUIObservation: .pausedAtLimit
        )
        func observation() -> UnownedPowerUIObservation? {
            resolvedUnownedPowerUIObservation(configuration: config, status: report, now: now)
        }
        func menuState() -> ChargeLimitAgentPresentationState {
            .resolve(configuration: config, status: report, now: now)
        }
        #expect(observation() == .pausedAtLimit && menuState() == .systemPausedAtLimit)
        #expect(!shouldPresentChargeLimitStatusItem(configuration: config, status: report, now: now))
        #expect(try JSONDecoder().decode(ChargeProtectionStatus.self, from: JSONEncoder().encode(report)) == report)
        report.unownedPowerUIObservation = nil
        #expect(try JSONDecoder().decode(ChargeProtectionStatus.self, from: JSONEncoder().encode(report)).unownedPowerUIObservation == nil)
        report.unownedPowerUIObservation = .pausedAtLimit
        report.systemChargeOverride = .chargingToFull
        #expect(observation() == nil && menuState() == .systemTemporaryFullCharge)
        report.systemChargeOverride = .inactive
        report.systemCalibration = .calibrating
        #expect(observation() == nil && menuState() == .systemCalibration)
        report.systemCalibration = .inactive
        report.lastError = "Actual helper error"
        #expect(observation() == nil && menuState() == .attentionRequired)
        report.lastError = nil
        report.timestamp = now.addingTimeInterval(-61)
        #expect(observation() == nil && menuState() == .protectionUnconfirmed)
        report.timestamp = now
        config.renewRevision(now: now)
        #expect(observation() == nil && menuState() == .protectionUnconfirmed)
    }

    @Test(arguments: AgentLanguage.allCases.filter { $0 != .system })
    func waitingBelowFullCopyMatchesAcrossBothInterfaces(_ language: AgentLanguage) throws {
        let appLanguage = try #require(AppLanguage(rawValue: language.rawValue))
        let key = "powerUIWaitingBelowFull"
        let copy = AgentL10n.text(key, language: language)
        #expect(copy.contains("100"))
        #expect(copy == L10n.text(key, appLanguage))
    }

    @Test(arguments: AgentLanguage.allCases.filter { $0 != .system })
    func pauseCopyMatchesAcrossBothInterfaces(_ language: AgentLanguage) throws {
        let appLanguage = try #require(AppLanguage(rawValue: language.rawValue))
        let copy = AgentL10n.text("systemPowerUIPaused", language: language)
        #expect(copy.contains("macOS") && copy.contains("80"))
        #expect(copy == L10n.text("systemPowerUIPaused", appLanguage))
        if language == .simplifiedChinese { #expect(copy == "macOS 已在 80% 暂停充电") }
        let aboveLimit = AgentL10n.text("systemPowerUIPausedAboveLimit", language: language)
        #expect(aboveLimit.contains("macOS") && !aboveLimit.contains("80"))
        #expect(aboveLimit == L10n.text("systemPowerUIPausedAboveLimit", appLanguage))
    }
}
