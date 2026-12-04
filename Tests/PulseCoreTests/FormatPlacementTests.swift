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
        #expect(Thresholds.temperature(60) == .normal)
        #expect(Thresholds.temperature(80) == .warning)
        #expect(Thresholds.temperature(90) == .critical)
        #expect(Thresholds.usage(0.95) == .critical)
        #expect(Thresholds.health(0.75) == .warning)
        #expect(Thresholds.pressure(.critical) == .critical)
    }
}

struct WidgetPlacementTests {
    let main = (id: UInt32(1), frame: CGRect(x: 0, y: 0, width: 1000, height: 800))
    let side = (id: UInt32(2), frame: CGRect(x: 1000, y: 0, width: 500, height: 400))
    let size = CGSize(width: 100, height: 100)

    @Test func roundTripsOnSameScreen() {
        let rel = WidgetPlacement.relative(origin: CGPoint(x: 1225, y: 150), size: size, screen: side.frame)
        let origin = WidgetPlacement.origin(relative: rel, size: size, screenID: 2, screens: [main, side])
        #expect(origin == CGPoint(x: 1225, y: 150))
    }
    @Test func missingScreenFallsBackToFirst() {
        let origin = WidgetPlacement.origin(relative: CGPoint(x: 1, y: 0), size: size, screenID: 9, screens: [main])
        #expect(origin == CGPoint(x: 900, y: 0))
    }
    @Test func relativeIsClamped() {
        let rel = WidgetPlacement.relative(origin: CGPoint(x: -50, y: 5000), size: size, screen: main.frame)
        #expect(rel == CGPoint(x: 0, y: 1))
    }
    @Test func configRoundTripsAsJSON() throws {
        let c = WidgetConfig(size: .medium, layer: .floating, metrics: [.cpu, .sensors])
        let data = try JSONEncoder().encode([c])
        #expect(try JSONDecoder().decode([WidgetConfig].self, from: data) == [c])
    }
}
