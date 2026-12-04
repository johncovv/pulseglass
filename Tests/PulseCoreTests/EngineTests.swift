import Testing
@testable import PulseCore

struct SamplerScheduleTests {
    let intervals = Intervals.default

    @Test func runsImmediatelyThenRespectsInterval() {
        var s = SampleSchedule()
        #expect(s.due(tick: 0, demanded: [.memory], fast: false, intervals: intervals) == [.memory])
        #expect(s.due(tick: 4, demanded: [.memory], fast: false, intervals: intervals) == [])
        #expect(s.due(tick: 5, demanded: [.memory], fast: false, intervals: intervals) == [.memory])
    }
    @Test func fastModeIsEverySecondExceptBattery() {
        var s = SampleSchedule()
        _ = s.due(tick: 0, demanded: [.memory, .battery], fast: true, intervals: intervals)
        #expect(s.due(tick: 1, demanded: [.memory, .battery], fast: true, intervals: intervals) == [.memory])
        #expect(intervals.interval(for: .battery, fast: true) == 10)
    }
    @Test func retryRunsNextTick() {
        var s = SampleSchedule()
        _ = s.due(tick: 0, demanded: [.cpu], fast: false, intervals: intervals)
        s.retry(.cpu)
        #expect(s.due(tick: 1, demanded: [.cpu], fast: false, intervals: intervals) == [.cpu])
    }
    @Test func undemandedMetricIsForgotten() {
        var s = SampleSchedule()
        _ = s.due(tick: 0, demanded: [.network], fast: false, intervals: intervals)
        _ = s.due(tick: 1, demanded: [], fast: false, intervals: intervals)
        #expect(s.due(tick: 1, demanded: [.network], fast: false, intervals: intervals) == [.network])
    }
    @Test func nothingDemandedRunsNothing() {
        var s = SampleSchedule()
        #expect(s.due(tick: 0, demanded: [], fast: true, intervals: intervals).isEmpty)
    }
}

@MainActor
struct DemandAndStoreTests {
    @Test func demandUnionsClaims() {
        let d = DemandRegistry()
        d.set("bar", metrics: [.cpu])
        d.set("popover", metrics: [.gpu], fast: true)
        #expect(d.demanded == [.cpu, .gpu])
        #expect(d.fast)
        d.remove("popover")
        #expect(d.demanded == [.cpu])
        #expect(!d.fast)
    }
    @Test func storeKeepsHistory() {
        let store = MetricsStore()
        var snap = Snapshot()
        for v in 0..<70 {
            snap.gpu = GPUReading(utilization: Double(v) / 100)
            store.apply(snap)
        }
        #expect(store.gpu?.utilization == 0.69)
        #expect(store.history(.gpu).values.count == 60)
        #expect(store.history(.gpu).values.last == 0.69)
    }
    @Test func ringBufferKeepsOrder() {
        var r = RingBuffer(capacity: 3)
        for v in [1.0, 2, 3, 4] { r.append(v) }
        #expect(r.values == [2, 3, 4])
    }
}

struct SamplerTests {
    @Test func cpuIsAvailableOnSecondTick() async {
        let sampler = Sampler()
        let clock = ContinuousClock()
        let first = await sampler.tick(0, at: clock.now, demanded: [.cpu], fast: false, intervals: .default)
        #expect(first.cpu == nil)
        let second = await sampler.tick(1, at: clock.now, demanded: [.cpu], fast: false, intervals: .default)
        #expect(second.cpu != nil)
    }
}
