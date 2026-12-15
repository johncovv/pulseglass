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
        let layout = [CPUClusterLayout(name: "Performance", cores: Array(0..<10)), CPUClusterLayout(name: "Super", cores: Array(10..<15))]
        let usages = Array(repeating: 0.2, count: 10) + Array(repeating: 0.8, count: 5)
        let clusters = CPUMath.clusters(usages: usages, layout: layout)
        #expect(clusters.map(\.name) == ["Performance", "Super"])
        #expect(abs(clusters[0].usage - 0.2) < 1e-9)
        #expect(abs(clusters[1].usage - 0.8) < 1e-9)
    }
    @Test func layoutFromDeviceTreeTypes() {
        // M5 Pro: "M" 0–9 (perflevel1 "Performance"), "P" 10–14 (perflevel0 "Super")
        let m5 = Dictionary(uniqueKeysWithValues: (0..<15).map { ($0, $0 < 10 ? "M" : "P") })
        #expect(CPUMath.layout(clusterTypes: m5, levels: [("Super", 5), ("Performance", 10)])
                == [CPUClusterLayout(name: "Performance", cores: Array(0..<10)), CPUClusterLayout(name: "Super", cores: Array(10..<15))])
        // M1 Ultra: dois chips, cada um com E e P intercalados nos IDs
        let ultra = Dictionary(uniqueKeysWithValues: (0..<20).map { ($0, $0 % 10 < 2 ? "E" : "P") })
        let layout = CPUMath.layout(clusterTypes: ultra, levels: [("Performance", 16), ("Efficiency", 4)])
        #expect(layout?.map(\.name) == ["Efficiency", "Performance"])
        #expect(layout?.first?.cores == [0, 1, 10, 11])
        // Contagem diferente do sysctl: não confia no device tree
        #expect(CPUMath.layout(clusterTypes: [0: "E", 1: "P"], levels: [("Performance", 2), ("Efficiency", 1)]) == nil)
    }
    @Test func liveLayoutCoversEveryCore() {
        let cores = CPUTopology.layout().flatMap(\.cores).sorted()
        #expect(cores == Array(0..<ProcessInfo.processInfo.activeProcessorCount))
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
