import Testing
@testable import PulseCore

@MainActor
struct MenuBarSummaryTests {
    func store() -> MetricsStore {
        let s = MetricsStore()
        var snap = Snapshot()
        snap.cpu = CPUReading(total: 0.18, clusters: [], cores: [0.18])
        snap.sensors = SensorReading(groups: [.cpu: GroupTemperature(average: 52.4, maximum: 60)], fans: [])
        snap.memory = MemoryReading(total: 100, app: 50, wired: 10, compressed: 2, swapUsed: 0, pressure: .normal)
        s.apply(snap)
        return s
    }

    @Test func joinsSelectedMetrics() {
        #expect(MetricSummary.menuBarTitle([.cpu, .sensors], in: store(), unit: .celsius) == "18% · 52°")
    }
    @Test func missingValueShowsDash() {
        #expect(MetricSummary.menuBarTitle([.gpu], in: store(), unit: .celsius) == "—")
    }
    @Test func alertUsesWorstLevelIncludingWatchedMetrics() {
        let s = MetricsStore()
        var snap = Snapshot()
        snap.cpu = CPUReading(total: 0.1, clusters: [], cores: [0.1])
        snap.sensors = SensorReading(groups: [.cpu: GroupTemperature(average: 90, maximum: 95)], fans: [])
        s.apply(snap)
        #expect(MetricSummary.alertLevel(in: s) == .critical)
        #expect(MetricSummary.alertLevel(in: store()) == .normal)
    }
    @Test func menuBarSelectionIsCappedAtTwo() {
        #expect(MetricSummary.clampMenuBar([.cpu, .memory, .sensors]) == [.cpu, .memory])
        #expect(MetricSummary.clampMenuBar([]) == [.cpu])
    }
}
