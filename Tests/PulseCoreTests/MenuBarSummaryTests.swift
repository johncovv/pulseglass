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

@MainActor
struct MenuSectionsTests {
    func store() -> MetricsStore {
        let s = MetricsStore()
        var snap = Snapshot()
        snap.cpu = CPUReading(total: 0.04, clusters: [.init(name: "Performance", usage: 0.05), .init(name: "Super", usage: 0.01)], cores: [0.04])
        snap.memory = MemoryReading(total: 48 << 30, app: 20 << 30, wired: 4 << 30, compressed: 6 << 30, swapUsed: 0, pressure: .normal)
        snap.sensors = SensorReading(groups: [.cpu: GroupTemperature(average: 37, maximum: 38), .gpu: GroupTemperature(average: 36.6, maximum: 90),
                                              .soc: GroupTemperature(average: 37, maximum: 38)],
                                     fans: [FanReading(rpm: 0, minRPM: 0, maxRPM: 7826), FanReading(rpm: 2312, minRPM: 0, maxRPM: 7826)])
        snap.battery = BatteryReading(percent: 80, isCharging: false, isPluggedIn: true, cycleCount: 6, designCycleCount: 1000,
                                      health: 1.019, minutesRemaining: nil, systemWatts: 4.6, batteryWatts: nil, adapterWatts: 60)
        s.apply(snap)
        return s
    }
    func section(_ title: String) -> MenuSection? {
        MetricSummary.menuSections(in: store(), unit: .celsius).first { $0.title == title }
    }

    @Test func sectionOrder() {
        #expect(MetricSummary.menuSections(in: store(), unit: .celsius).map(\.title)
                == ["Processador", "Memória", "Temperaturas", "Bateria", "Disco e rede"])
    }
    @Test func processorListsClusters() {
        #expect(section("Processador")?.rows == [DetailRow(title: "Núcleos Performance", value: "5%"),
                                                  DetailRow(title: "Núcleos Super", value: "1%")])
    }
    @Test func temperaturesArePairedAndUseWorstLevel() {
        let rows = section("Temperaturas")?.rows ?? []
        #expect(rows.first == DetailRow(title: "CPU · GPU", value: "37° · 37°", level: .critical))
        #expect(rows.contains(DetailRow(title: "SoC", value: "37°")))       // SSD ausente: só o que existe
        #expect(rows.last == DetailRow(title: "Ventoinhas", value: "0 · 2312 rpm"))
    }
    @Test func batteryShowsRealHealth() {
        #expect(section("Bateria")?.rows == [
            DetailRow(title: "Carga", value: "80% · na tomada"),
            DetailRow(title: "Ciclos", value: "6 de 1000 · saúde 102%"),
            DetailRow(title: "Consumo", value: "4.6 W · carregador 60 W"),
        ])
    }
    @Test func missingDataShowsCollecting() {
        let rows = MetricSummary.menuSections(in: MetricsStore(), unit: .celsius).first { $0.title == "Bateria" }?.rows
        #expect(rows == [DetailRow(title: "Coletando…", value: "")])
    }
}
