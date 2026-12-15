import Testing
import Foundation
import CoreGraphics
@testable import PulseCore

struct FormatTests {
    @Test func percent() { #expect(Format.percent(0.183) == "18%"); #expect(Format.percent(1.2) == "100%") }
    @Test func temperature() {
        #expect(Format.temperature(52.4, unit: .celsius) == "52°")
        #expect(Format.temperature(50, unit: .fahrenheit) == "122°")
    }
    @Test func rate() {
        #expect(Format.rate(0) == "0 K")
        #expect(Format.rate(850_000) == "850 K")
        #expect(Format.rate(1_230_000) == "1.2 M")
        #expect(Format.rate(12_300_000) == "12 M")
        #expect(Format.rate(1_100_000_000) == "1.1 G")
    }
    @Test func minutes() { #expect(Format.minutes(534) == "8h54") ; #expect(Format.minutes(45) == "45 min") }
    @Test func levels() {
        #expect(Thresholds.temperature(60, fanless: false) == .normal)
        #expect(Thresholds.temperature(80, fanless: false) == .warning)
        #expect(Thresholds.temperature(90, fanless: false) == .critical)
        #expect(Thresholds.temperature(80, fanless: true) == .normal)
        #expect(Thresholds.temperature(90, fanless: true) == .warning)
        #expect(Thresholds.temperature(100, fanless: true) == .critical)
        #expect(Thresholds.usage(0.95) == .critical)
        #expect(Thresholds.health(0.75) == .warning)
        #expect(Thresholds.pressure(.critical) == .critical)
    }
}

struct DiskFormatTests {
    @Test func diskSizesUseDecimalUnitsLikeFinder() {
        #expect(Format.disk(995_000_000_000).contains("995"))
        #expect(Format.disk(0) == "0 MB")                         // nada de "Zero kB"
        #expect(Format.bytes(1_073_741_824).contains("1"))      // memória continua em base 1024
    }
}
