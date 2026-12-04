import Testing
import Foundation
@testable import PulseCore

struct CPUMathTests {
    @Test func usageFromTicks() {
        let a = [CoreTicks(user: 100, system: 50, idle: 850, nice: 0)]
        let b = [CoreTicks(user: 150, system: 100, idle: 900, nice: 0)]
        #expect(CPUMath.usage(previous: a, current: b) == [100.0 / 150.0])
    }
    @Test func wrapsAround() {
        let a = [CoreTicks(user: .max - 9, system: 0, idle: 0, nice: 0)]
        let b = [CoreTicks(user: 10, system: 0, idle: 20, nice: 0)]
        #expect(CPUMath.usage(previous: a, current: b) == [0.5])
    }
    @Test func idleCoreIsZero() {
        let t = [CoreTicks(user: 1, system: 1, idle: 1, nice: 0)]
        #expect(CPUMath.usage(previous: t, current: t) == [0])
    }
    @Test func clustersFollowLogicalOrder() {
        // M5 Pro: ids 0–9 = "Performance" (perflevel1), ids 10–14 = "Super" (perflevel0)
        let layout = [CPUClusterLayout(name: "Performance", count: 10), CPUClusterLayout(name: "Super", count: 5)]
        let usages = Array(repeating: 0.2, count: 10) + Array(repeating: 0.8, count: 5)
        let clusters = CPUMath.clusters(usages: usages, layout: layout)
        #expect(clusters.map(\.name) == ["Performance", "Super"])
        #expect(abs(clusters[0].usage - 0.2) < 1e-9)
        #expect(abs(clusters[1].usage - 0.8) < 1e-9)
    }
    @Test func liveCollectorWarmsUp() {
        var c = CPUCollector()
        let clock = ContinuousClock()
        #expect(c.sample(at: clock.now) == nil)
        let r = c.sample(at: clock.now)
        #expect(r != nil)
        #expect((r?.cores.count ?? 0) == ProcessInfo.processInfo.activeProcessorCount)
    }
}
