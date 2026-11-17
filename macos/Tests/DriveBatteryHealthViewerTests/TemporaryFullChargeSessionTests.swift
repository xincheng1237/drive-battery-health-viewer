import ChargeProtectionCore
import Foundation
import Testing

struct TemporaryFullChargeSessionTests {
    @Test func confirmedDisconnectionRestoresSavedLimitOnReconnect() {
        var configuration = ChargeProtectionConfiguration(
            enabled: true, fixedLimit: .eighty, temporaryFullCharge: true, revision: UUID()
        )
        var session = TemporaryFullChargeSession()
        let machine = ChargeProtectionStateMachine()

        #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: true,
                                   systemAdapterConnected: true, usingBatteryPower: false)))
        #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: false,
                                   systemAdapterConnected: false, usingBatteryPower: true)))
        #expect(Bool(session.shouldEnd(configuration: configuration, adapterConnected: false,
                                  systemAdapterConnected: false, usingBatteryPower: true)))
        configuration.temporaryFullCharge = false
        configuration.renewRevision()

        let below = machine.decide(configuration: configuration,
                                   battery: .init(percentage: 75, fullyCharged: false, adapterConnected: true),
                                   holdingLimit: nil)
        let at = machine.decide(configuration: configuration,
                                battery: .init(percentage: 80, fullyCharged: false, adapterConnected: true),
                                holdingLimit: nil)
        let above = machine.decide(configuration: configuration,
                                   battery: .init(percentage: 85, fullyCharged: false, adapterConnected: true),
                                   holdingLimit: nil)
        #expect(!below.holdingAfterDecision)
        #expect(below.actuation != .holdCharging)
        #expect(at.actuation == .holdCharging)
        #expect(above.actuation == .holdCharging)

        var powerUI = PowerUIProtectionCoordinator()
        let input = PowerUIProtectionCoordinator.Input(
            batteryPercentage: 80, isCharging: true, adapterConnected: true,
            systemAdapterConnected: true, checkpoint: 0, engaged: false,
            temporarilyDisabled: false, calibrationSuspended: false,
            hasOwnership: false, isHoldApplied: false,
            pauseSignalsKnown: true, powerUIActive: false
        )
        #expect(powerUI.evaluate(input: input).request != nil)
        var paused = input
        paused.temporarilyDisabled = true
        #expect(powerUI.evaluate(input: paused).request == nil)
        paused.temporarilyDisabled = false
        paused.calibrationSuspended = true
        #expect(powerUI.evaluate(input: paused).request == nil)
    }

    @Test func transientConflictingAndUnavailableSamplesCannotCompleteDisconnection() {
        var configuration = ChargeProtectionConfiguration(
            enabled: true, fixedLimit: .eighty, temporaryFullCharge: true, revision: UUID()
        )
        var session = TemporaryFullChargeSession()
        for _ in 0..<2 {
            #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: false,
                                            systemAdapterConnected: false, usingBatteryPower: true)))
        }
        #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: true,
                                        systemAdapterConnected: true, usingBatteryPower: false)))
        for (adapter, system, onBattery): (Bool?, Bool?, Bool?) in [
            (false, true, true), (true, false, true), (false, nil, true), (nil, nil, nil),
            (false, false, false), (true, true, false)
        ] {
            #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: false,
                                       systemAdapterConnected: false, usingBatteryPower: true)))
            #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: adapter,
                                       systemAdapterConnected: system, usingBatteryPower: onBattery)))
        }

        #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: false,
                                   systemAdapterConnected: false, usingBatteryPower: true)))
        configuration.renewRevision()
        #expect(!Bool(session.shouldEnd(configuration: configuration, adapterConnected: false,
                                   systemAdapterConnected: false, usingBatteryPower: true)))
        #expect(Bool(session.shouldEnd(configuration: configuration, adapterConnected: false,
                                  systemAdapterConnected: false, usingBatteryPower: true)))
    }
}
