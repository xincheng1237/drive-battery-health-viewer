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

    @Test func onlySlowPollsWarnAndRepeatedDelaysAreThrottled() {
        let start = ContinuousClock().now
        var timing = ChargeHelperTiming()
        let normal = timing.shouldWarn(work: .milliseconds(7_999), sleep: .seconds(4), now: start)
        #expect(!normal)
        let slowWork = timing.shouldWarn(work: .seconds(8), sleep: .seconds(5), now: start)
        #expect(slowWork)
        let repeated = timing.shouldWarn(work: .seconds(9), sleep: .seconds(12), now: start + .seconds(59))
        #expect(!repeated)
        let lateWake = timing.shouldWarn(work: .seconds(1), sleep: .seconds(11), now: start + .seconds(60))
        #expect(lateWake)
        let recovered = timing.shouldWarn(work: .seconds(1), sleep: .seconds(5), now: start + .seconds(120))
        #expect(!recovered)
    }
}
