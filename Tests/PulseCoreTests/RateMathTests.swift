import Testing
@testable import PulseCore

struct RateMathTests {
    @Test func computesPerSecond() {
        #expect(RateMath.rate(previous: 1_000, current: 3_000, seconds: 2) == 1_000)
    }
    @Test func resetReturnsNil() {
        #expect(RateMath.rate(previous: 5_000, current: 10, seconds: 2) == nil)
    }
    @Test func zeroIntervalReturnsNil() {
        #expect(RateMath.rate(previous: 1, current: 2, seconds: 0) == nil)
    }
}
