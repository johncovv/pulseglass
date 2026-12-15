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

    @Test func perProcessRatesKeepExecutableName() {
        let prev = [ProcessCounters(pid: 7, start: 1, app: .init(name: "Spotify", bundlePath: "/Applications/Spotify.app"),
                                    name: "Spotify Helper (Renderer)", cpuNanos: 0)]
        let cur = [ProcessCounters(pid: 7, start: 1, app: .init(name: "Spotify", bundlePath: "/Applications/Spotify.app"),
                                   name: "Spotify Helper (Renderer)", memory: 42, cpuNanos: 3_000_000_000)]
        let p = ProcessMath.processes(previous: prev, current: cur, seconds: 2, cores: 2).first
        #expect(p?.name == "Spotify Helper (Renderer)")
        #expect(p?.app.name == "Spotify")
        #expect(p?.cpu == 0.75)           // 1,5 núcleo de 2
        #expect(p?.memory == 42)
    }

    @Test func appsSumTheirProcesses() {
        let a = AppIdentity(name: "A", bundlePath: nil)
        let apps = ProcessMath.apps([ProcessUsage(pid: 1, name: "a1", app: a, memory: 10, cpu: 0.1),
                                     ProcessUsage(pid: 2, name: "a2", app: a, memory: 5, cpu: 0.2, gpu: 0.3)])
        #expect(apps.count == 1)
        #expect(apps.first?.processes == 2)
        #expect(apps.first?.memory == 15)
        #expect(abs((apps.first?.cpu ?? 0) - 0.3) < 1e-12)
        #expect(apps.first?.gpu == 0.3)
    }

    @Test func gpuMergesByPidAndKeepsSystemClients() {
        let merged = ProcessMath.merging(gpu: [c(1, "A", gpu: 500), c(99, "WindowServer", gpu: 800)],
                                         into: [c(1, "A", cpu: 10), c(2, "B")])
        #expect(merged.count == 3)
        #expect(merged.first { $0.pid == 1 }?.gpuNanos == 500)
        #expect(merged.first { $0.pid == 1 }?.cpuNanos == 10)
        #expect(merged.first { $0.pid == 99 }?.name == "WindowServer")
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

struct ProcessTableLiveTests {
    @Test func tableNeedsTwoSamplesThenListsThisProcess() async throws {
        var c = ProcessCollector()
        let clock = ContinuousClock()
        #expect(c.sampleTable(at: clock.now) == nil)
        try await Task.sleep(for: .milliseconds(200))
        let rows = c.sampleTable(at: clock.now) ?? []
        #expect(rows.contains { $0.pid == ProcessInfo.processInfo.processIdentifier })
        #expect(rows.allSatisfy { !$0.name.isEmpty })
    }
}
