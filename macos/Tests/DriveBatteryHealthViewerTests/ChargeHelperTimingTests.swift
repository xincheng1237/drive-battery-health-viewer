import ChargeProtectionCore
import Foundation
import Testing

struct ChargeHelperTimingTests {
    @Test func stableStatusRefreshesInTheNextFiveSecondBucket() {
        let timestamp = Date(timeIntervalSince1970: 2_000_000_000)
        let first = ChargeHelperTiming.heartbeatBucket(at: timestamp)
        #expect(ChargeHelperTiming.intervalSeconds == 5)
        #expect(ChargeHelperTiming.heartbeatBucket(at: timestamp.addingTimeInterval(4.999)) == first)
        #expect(ChargeHelperTiming.heartbeatBucket(at: timestamp.addingTimeInterval(5)) == first + 1)
    }

    @Test func suspendedTimeDoesNotTriggerWarningButAwakeDelaysDo() {
        let started = ContinuousClock().now
        var timing = ChargeHelperTiming()
        let wake = started + .seconds(3_600)
        let suspended = timing.shouldWarn(uptimeWork: .seconds(1), uptimeSleep: .seconds(5), now: wake)
        #expect(!suspended)
        let awakeDelay = timing.shouldWarn(uptimeWork: .seconds(1), uptimeSleep: .seconds(11),
                                          now: wake + .seconds(12))
        #expect(awakeDelay)

        var workTiming = ChargeHelperTiming()
        let asleepDuringWork = workTiming.shouldWarn(uptimeWork: .seconds(2), uptimeSleep: .seconds(5), now: wake)
        #expect(!asleepDuringWork)
        let blockedWork = workTiming.shouldWarn(uptimeWork: .seconds(8), uptimeSleep: .seconds(5),
                                               now: wake + .seconds(13))
        #expect(blockedWork)
    }

    @Test func onlySlowPollsWarnAndRepeatedDelaysAreThrottled() {
        let start = ContinuousClock().now
        var timing = ChargeHelperTiming()
        let normal = timing.shouldWarn(uptimeWork: .milliseconds(7_999), uptimeSleep: .seconds(4), now: start)
        #expect(!normal)
        let slowWork = timing.shouldWarn(uptimeWork: .seconds(8), uptimeSleep: .seconds(5), now: start)
        #expect(slowWork)
        let repeated = timing.shouldWarn(uptimeWork: .seconds(9), uptimeSleep: .seconds(12), now: start + .seconds(59))
        #expect(!repeated)
        let lateWake = timing.shouldWarn(uptimeWork: .seconds(1), uptimeSleep: .seconds(11), now: start + .seconds(60))
        #expect(lateWake)
        let recovered = timing.shouldWarn(uptimeWork: .seconds(1), uptimeSleep: .seconds(5), now: start + .seconds(120))
        #expect(!recovered)
    }
}
