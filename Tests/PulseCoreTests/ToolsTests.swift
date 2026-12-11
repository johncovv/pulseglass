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
