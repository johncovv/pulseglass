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

    @Test func barValues() {
        #expect(MetricSummary.barValue(.cpu, in: store(), unit: .celsius) == "18%")
        #expect(MetricSummary.barValue(.sensors, in: store(), unit: .celsius) == "52°")
        #expect(MetricSummary.barValue(.gpu, in: store(), unit: .celsius) == "—")
    }
    @Test func batteryAndCyclesAreSeparate() {
        let s = store()
        var snap = Snapshot()
        snap.battery = BatteryReading(percent: 80, isCharging: false, isPluggedIn: true, cycleCount: 6, designCycleCount: 1000,
                                      health: 1, minutesRemaining: nil, systemWatts: nil, batteryWatts: nil, adapterWatts: nil)
        s.apply(snap)
        #expect(MetricSummary.barValue(.battery, in: s, unit: .celsius) == "80%")
        #expect(MetricSummary.barValue(.cycles, in: s, unit: .celsius) == "6")
        #expect(MetricSummary.barSymbol(.cycles, in: s) == "arrow.trianglehead.2.clockwise.rotate.90")
        #expect(BarItem.cycles.metric == .battery)
    }
    @Test func barItemKeepsSavedRawValues() {
        #expect(BarItem(rawValue: "sensors") == .sensors)   // compatível com preferências já salvas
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
    @Test func menuBarAcceptsManyMetricsWithoutDuplicates() {
        #expect(MetricSummary.clampMenuBar([.cpu, .memory, .cycles, .cpu, .battery]) == [.cpu, .memory, .cycles, .battery])
    }
    @Test func emptyMenuBarFallsBackToDefault() {
        #expect(MetricSummary.clampMenuBar([]) == [.cpu, .memory])
        #expect(MetricSummary.defaultMenuBar == [.cpu, .memory])
    }
}
