import Testing
import Foundation
@testable import PulseCore

struct DiskNetworkTests {
    @Test func networkCountersAreReadable() {
        let c = NetworkCollector.readCounters()
        #expect(c != nil)
    }
    @Test func networkWarmsUpThenReportsRates() async throws {
        var n = NetworkCollector()
        let clock = ContinuousClock()
        #expect(n.sample(at: clock.now) == nil)
        try await Task.sleep(for: .milliseconds(50))
        let r = n.sample(at: clock.now)
        #expect(r != nil)
        #expect((r?.downPerSecond ?? -1) >= 0)
    }
    @Test func diskReportsCapacity() async throws {
        var d = DiskCollector()
        let clock = ContinuousClock()
        _ = d.sample(at: clock.now)
        try await Task.sleep(for: .milliseconds(50))
        let r = d.sample(at: clock.now)
        #expect((r?.totalBytes ?? 0) > 0)
        #expect((r?.freeBytes ?? -1) >= 0)
    }
}
