import Testing
import Foundation
@testable import PulseCore

struct NetworkQualityTests {
    @Test func parsesParallelResult() throws {
        let json = #"{"base_rtt": 9.44, "dl_throughput": 652565888, "ul_throughput": 41000000, "responsiveness": 1500, "interface_name": "en0"}"#
        let r = try #require(NetworkQuality.parse(Data(json.utf8)))
        #expect(r.downloadBitsPerSecond == 652_565_888)
        #expect(r.uploadBitsPerSecond == 41_000_000)
        #expect(r.idleLatencyMs == 9.44)
        #expect(r.loadedLatencyMs == 40)          // 60000 / 1500 RPM
        #expect(r.interface == "en0")
    }
    @Test func sequentialResultAveragesResponsiveness() throws {
        let json = #"{"dl_throughput": 1, "ul_throughput": 1, "dl_responsiveness": 1000, "ul_responsiveness": 3000}"#
        #expect(try #require(NetworkQuality.parse(Data(json.utf8))).loadedLatencyMs == 30)
    }
    @Test func garbageIsNil() {
        #expect(NetworkQuality.parse(Data("erro".utf8)) == nil)
        #expect(NetworkQuality.parse(Data("{}".utf8)) == nil)
    }
    @Test func megabitsFormatting() {
        #expect(NetworkQuality.megabits(652_565_888) == "653 Mbps")
        #expect(NetworkQuality.megabits(4_200_000) == "4,2 Mbps")
    }
}

struct CleanupTests {
    private func tempDir() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pg-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try Data(count: 10_000).write(to: url.appendingPathComponent("a.bin"))
        try Data(count: 20_000).write(to: url.appendingPathComponent("sub/b.bin"))
        return url
    }

    @Test func sizeCountsNestedFiles() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(DiskUsage.allocatedSize(of: dir) >= 30_000)
    }
    @Test func missingFolderIsZero() {
        #expect(DiskUsage.allocatedSize(of: URL(fileURLWithPath: "/nao/existe/\(UUID())")) == 0)
    }
    @Test func clearingKeepsTheFolderButRemovesContents() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try DiskUsage.removeContents(of: dir)
        #expect(FileManager.default.fileExists(atPath: dir.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
    }
    @Test func catalogOnlyTouchesCachesInsideHome() {
        let home = URL(fileURLWithPath: "/Users/teste")
        for target in CacheTarget.catalog {
            for url in target.folders(home: home) {
                #expect(url.path.hasPrefix("/Users/teste/"))
                #expect(url.path != "/Users/teste/Library/Caches")   // nunca a pasta de caches inteira
            }
        }
        #expect(Set(CacheTarget.catalog.map(\.id)).count == CacheTarget.catalog.count)
    }
    @Test func parsesUnavailableSimulators() throws {
        let json = #"{"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-17-0": [{"udid": "A", "isAvailable": false}, {"udid": "B", "isAvailable": true}], "x": [{"udid": "C", "isAvailable": false}]}}"#
        #expect(Set(CacheTarget.unavailableSimulators(fromJSON: Data(json.utf8))) == ["A", "C"])
    }
}

struct NetworkQualityLiveTests {
    @Test func parsesProgressLine() throws {
        let p = try #require(NetworkQuality.parseProgress("Downlink: 544.973 Mbps, 0 RPM - Uplink: 0.000 Mbps, 0 RPM"))
        #expect(p.downloadMbps == 544.973)
        #expect(p.uploadMbps == 0)
        let g = try #require(NetworkQuality.parseProgress("\u{1B}[2KDownlink: 1.2 Gbps, 1608 RPM - Uplink: 900 Kbps, 12 RPM"))
        #expect(g.downloadMbps == 1200)
        #expect(g.uploadMbps == 0.9)
        #expect(NetworkQuality.parseProgress("==== SUMMARY ====") == nil)
    }
    @Test func parsesSummary() throws {
        let lines = ["==== SUMMARY ====", "Uplink capacity: 268.533 Mbps", "Downlink capacity: 561.253 Mbps",
                     "Uplink Responsiveness: Medium (99.451 milliseconds | 603 RPM)",
                     "Downlink Responsiveness: High (30.794 milliseconds | 1948 RPM)",
                     "Idle Latency: 10.437 milliseconds | 5748 RPM"]
        let r = try #require(NetworkQuality.parseSummary(lines))
        #expect(r.downloadBitsPerSecond == 561_253_000)
        #expect(r.uploadBitsPerSecond == 268_533_000)
        #expect(r.idleLatencyMs == 10.437)
        #expect(r.loadedLatencyMs == 99.451)            // o pior dos dois sentidos
        #expect(r.rating == .medium)                    // a nota da Apple, também o pior dos dois
    }
    @Test func phaseProgressGrowsAndNeverPassesTheEnd() {
        #expect(NetworkQuality.progress(phase: .download, elapsed: 0) == 0)
        #expect(NetworkQuality.progress(phase: .download, elapsed: 5) > 0.1)
        #expect(NetworkQuality.progress(phase: .download, elapsed: 60) < 0.5)
        #expect(NetworkQuality.progress(phase: .upload, elapsed: 0) >= 0.45)
        #expect(NetworkQuality.progress(phase: .upload, elapsed: 600) < 1)
    }
}

struct TrashContentsTests {
    @Test func removeWithProgressReportsEachItem() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pg-rm-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = (0..<3).map { dir.appendingPathComponent("f\($0)") }
        for f in files { try Data(count: 10).write(to: f) }
        let steps = Counter()
        let failed = Remover.delete(files, progress: { _ in steps.add() })
        #expect(failed.isEmpty)
        #expect(steps.value == 3)
    }
}
