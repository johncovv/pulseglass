import Testing
import Foundation
@testable import PulseCore

struct BatteryPaceTests {
    private let day: TimeInterval = 86_400

    @Test func cyclesPerDaySinceSetup() throws {
        let setup = Date(timeIntervalSince1970: 0)
        let pace = try #require(BatteryPace(cycles: 7, since: setup, now: setup.addingTimeInterval(14 * day)))
        #expect(pace.days == 14)
        #expect(pace.perDay == 0.5)
        #expect(pace.perYear == 182.5)
    }
    @Test func tooEarlyHasNoPace() {
        let setup = Date(timeIntervalSince1970: 0)
        #expect(BatteryPace(cycles: 1, since: setup, now: setup.addingTimeInterval(day / 2)) == nil)
    }
    @Test func yearsUntilDesignLimit() throws {
        let setup = Date(timeIntervalSince1970: 0)
        let pace = try #require(BatteryPace(cycles: 100, since: setup, now: setup.addingTimeInterval(365 * day)))
        #expect(pace.years(until: 1000) == 9)
        #expect(pace.years(until: 50) == 0)
    }
}

struct FullDiskAccessTests {
    @Test func readableProbeMeansGranted() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "fda-\(UUID().uuidString)")
        try Data("x".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(FullDiskAccess.isGranted(probes: [file.path]) == true)
    }
    @Test func missingProbesAreUnknown() {
        #expect(FullDiskAccess.isGranted(probes: ["/nao/existe/\(UUID().uuidString)"]) == nil)
    }
    @Test func unreadableProbeMeansDenied() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "fda-\(UUID().uuidString)")
        try Data("x".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(FullDiskAccess.isGranted(probes: [file.path]) == false)
    }
}

struct UptimeTests {
    @Test func formatsUptime() {
        #expect(MacStatus.uptimeText(seconds: 40 * 60) == "40 min")
        #expect(MacStatus.uptimeText(seconds: 5 * 3600 + 7 * 60) == "5 h 7 min")
        #expect(MacStatus.uptimeText(seconds: 3 * 86_400 + 2 * 3600) == "3 dias e 2 h")
        #expect(MacStatus.uptimeText(seconds: 86_400) == "1 dia")
    }
}
