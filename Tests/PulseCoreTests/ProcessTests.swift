import Testing
import Foundation
@testable import PulseCore

struct ProcessNamingTests {
    @Test func helpersGroupUnderOutermostApp() {
        let p = "/Applications/Microsoft Teams.app/Contents/Helpers/Microsoft Teams WebView.app/Contents/MacOS/Helper (Renderer)"
        #expect(ProcessNaming.app(forPath: p) == .init(name: "Microsoft Teams", bundlePath: "/Applications/Microsoft Teams.app"))
    }
    @Test func plainExecutableUsesFileName() {
        #expect(ProcessNaming.app(forPath: "/usr/libexec/trustd") == .init(name: "trustd", bundlePath: nil))
    }
    @Test func emptyPathHasNoApp() {
        #expect(ProcessNaming.app(forPath: "") == nil)
    }
}

struct ProcessMathTests {
    private func c(_ pid: Int32, _ name: String, mem: UInt64 = 0, cpu: UInt64 = 0, read: UInt64 = 0,
                   write: UInt64 = 0, gpu: UInt64 = 0, start: UInt64 = 1) -> ProcessCounters {
        ProcessCounters(pid: pid, start: start, app: .init(name: name, bundlePath: nil), memory: mem,
                        cpuNanos: cpu, diskRead: read, diskWritten: write, gpuNanos: gpu)
    }

    @Test func groupsByAppAndComputesRates() {
        let prev = [c(1, "A", cpu: 0, read: 0), c(2, "A", cpu: 0), c(3, "B", cpu: 0)]
        let cur = [c(1, "A", mem: 100, cpu: 1_000_000_000, read: 4_000), c(2, "A", mem: 50, cpu: 1_000_000_000),
                   c(3, "B", mem: 10, cpu: 500_000_000)]
        let apps = ProcessMath.usage(previous: prev, current: cur, seconds: 2, cores: 2)
        let a = apps.first { $0.name == "A" }
        #expect(a?.processes == 2)
        #expect(a?.memory == 150)
        #expect(a?.cpu == 0.5)            // 2 s de CPU em 2 s com 2 núcleos = metade da máquina
        #expect(a?.diskRead == 2_000)
        #expect(apps.first { $0.name == "B" }?.cpu == 0.125)
    }

    @Test func reusedPidOrNewProcessHasNoRate() {
        let prev = [c(1, "A", cpu: 9_000_000_000, start: 1)]
        let cur = [c(1, "A", cpu: 1_000_000_000, start: 2), c(2, "A", cpu: 5_000_000_000)]
        let a = ProcessMath.usage(previous: prev, current: cur, seconds: 1, cores: 1).first
        #expect(a?.cpu == 0)
    }

    @Test func gpuTimeIsFractionOfElapsed() {
        let apps = ProcessMath.usage(previous: [c(1, "W", gpu: 0)], current: [c(1, "W", gpu: 500_000_000)], seconds: 1, cores: 1)
        #expect(apps.first?.gpu == 0.5)
    }

    @Test func memoryTopKeepsAppsFrom300MB() {
        let mb: UInt64 = 1_048_576
        let apps = [AppUsage(name: "small", memory: 299 * mb), AppUsage(name: "big", memory: 2_000 * mb),
                    AppUsage(name: "mid", memory: 300 * mb)]
        #expect(ProcessMath.top(apps, for: .memory).map(\.name) == ["big", "mid"])
    }

    @Test func cpuTopSkipsIdleAndSortsDescending() {
        let apps = [AppUsage(name: "idle", cpu: 0.0005), AppUsage(name: "a", cpu: 0.002), AppUsage(name: "b", cpu: 0.3)]
        #expect(ProcessMath.top(apps, for: .cpu).map(\.name) == ["b", "a"])
    }

    @Test func diskTopSortsByTotalRate() {
        let apps = [AppUsage(name: "r", diskRead: 5_000), AppUsage(name: "w", diskWrite: 9_000), AppUsage(name: "0")]
        #expect(ProcessMath.top(apps, for: .disk).map(\.name) == ["w", "r"])
    }
}

struct GPUClientTests {
    @Test func parsesCreator() {
        #expect(GPUClients.parseCreator("pid 585, logd")?.pid == 585)
        #expect(GPUClients.parseCreator("pid 873, iconservicesagen")?.name == "iconservicesagen")
        #expect(GPUClients.parseCreator("garbage") == nil)
    }
    @Test func sumsAppUsageEntries() {
        let usage: [[String: Any]] = [["accumulatedGPUTime": 5], ["accumulatedGPUTime": 7], ["API": "Metal"]]
        #expect(GPUClients.gpuTime(usage) == 12)
    }
}

struct ProcessLiveTests {
    @Test func memoryDetailListsOwnProcesses() {
        var collector = ProcessCollector()
        let apps = collector.sample(.memory, at: ContinuousClock().now)
        #expect((apps?.count ?? 0) > 0)
        #expect(apps?.contains { $0.memory > 0 } == true)
    }
    @Test func cpuDetailNeedsTwoSamples() async throws {
        var collector = ProcessCollector()
        let clock = ContinuousClock()
        #expect(collector.sample(.cpu, at: clock.now) == nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(collector.sample(.cpu, at: clock.now) != nil)
    }
    @Test func gpuClientsAreReadable() {
        #expect(!GPUClients.read().isEmpty)
    }
}

struct AppUsageIdentityTests {
    @Test func sameNameFromBundleAndLooseExecutableHaveDifferentIDs() {
        let bundled = AppUsage(name: "PulseGlass", bundlePath: "/Applications/PulseGlass.app")
        let loose = AppUsage(name: "PulseGlass", bundlePath: nil)
        #expect(bundled.id != loose.id)
    }
}
