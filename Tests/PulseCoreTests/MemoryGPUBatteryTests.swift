import Testing
import Foundation
@testable import PulseCore

struct MemoryGPUBatteryTests {
    @Test func memoryLikeActivityMonitor() {
        let counts = VMCounts(internalPages: 1_000, purgeablePages: 100, wiredPages: 200, compressedPages: 50)
        let r = MemoryMath.reading(counts: counts, pageSize: 16_384, total: 48 << 30, swapUsed: 7, pressureLevel: 2)
        #expect(r.app == 900 * 16_384)
        #expect(r.used == (900 + 200 + 50) * 16_384)
        #expect(r.pressure == .warning)
        #expect(r.swapUsed == 7)
    }
    @Test func unknownPressureIsNormal() {
        let r = MemoryMath.reading(counts: .init(internalPages: 0, purgeablePages: 0, wiredPages: 0, compressedPages: 0),
                                   pageSize: 1, total: 1, swapUsed: 0, pressureLevel: 99)
        #expect(r.pressure == .normal)
    }
    @Test func purgeableLargerThanInternalDoesNotUnderflow() {
        let r = MemoryMath.reading(counts: .init(internalPages: 10, purgeablePages: 20, wiredPages: 0, compressedPages: 0),
                                   pageSize: 1, total: 100, swapUsed: 0, pressureLevel: 1)
        #expect(r.app == 0)
    }
    @Test func gpuUtilization() {
        #expect(GPUParser.reading(from: ["Device Utilization %": 49]) == GPUReading(utilization: 0.49))
        #expect(GPUParser.reading(from: [:]) == nil)
    }
    @Test func batteryFromRegistry() {
        let props: [String: Any] = [
            "CurrentCapacity": 81, "MaxCapacity": 100, "IsCharging": false, "ExternalConnected": true,
            "CycleCount": 6, "DesignCycleCount9C": 1000, "AppleRawMaxCapacity": 6368, "DesignCapacity": 6249,
            "TimeRemaining": 65535, "AvgTimeToEmpty": 534, "Voltage": 12359,
            "Amperage": NSNumber(value: UInt64(bitPattern: -488)),
            "AdapterDetails": ["Watts": 60], "PowerTelemetryData": ["SystemLoad": 6130],
        ]
        let r = BatteryParser.reading(from: props)
        #expect(r?.percent == 81)
        #expect(r?.cycleCount == 6)
        #expect(r?.designCycleCount == 1000)
        #expect(abs((r?.health ?? 0) - 6368.0 / 6249.0) < 1e-9)
        #expect(r?.minutesRemaining == nil)          // na tomada: sem estimativa
        #expect(abs((r?.batteryWatts ?? 0) - (-6.031)) < 0.01)
        #expect(r?.systemWatts == 6.13)
        #expect(r?.adapterWatts == 60)
    }
    @Test func batteryOnBatteryUsesAverageTime() {
        let r = BatteryParser.reading(from: ["CurrentCapacity": 50, "MaxCapacity": 100, "ExternalConnected": false,
                                             "TimeRemaining": 65535, "AvgTimeToEmpty": 300])
        #expect(r?.minutesRemaining == 300)
        #expect(r?.adapterWatts == nil)
    }
    @Test func noBatteryIsNil() {
        #expect(BatteryParser.reading(from: [:]) == nil)
    }
}
