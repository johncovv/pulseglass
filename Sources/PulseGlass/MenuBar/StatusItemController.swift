import AppKit
import SwiftUI
import Observation
import PulseCore

/// Texto curto e símbolo de cada métrica (usado na barra e nos widgets pequenos).
@MainActor
enum MetricSummary {
    static func value(for metric: Metric, in s: MetricsStore, unit: TemperatureUnit) -> String {
        switch metric {
        case .cpu: s.cpu.map { Format.percent($0.total) } ?? "—"
        case .gpu: s.gpu.map { Format.percent($0.utilization) } ?? "—"
        case .memory: s.memory.map { Format.percent($0.fraction) } ?? "—"
        case .sensors: s.sensors?.headline.map { Format.temperature($0, unit: unit) } ?? "—"
        case .battery: s.battery.map { "\($0.percent)% ↻\($0.cycleCount)" } ?? "—"
        case .network: s.network.map { "↓\(Format.rate($0.downPerSecond)) ↑\(Format.rate($0.upPerSecond))" } ?? "—"
        case .disk: s.disk.map { "R \(Format.rate($0.readPerSecond)) W \(Format.rate($0.writePerSecond))" } ?? "—"
        }
    }

    static func level(for metric: Metric, in s: MetricsStore) -> Level {
        switch metric {
        case .cpu: s.cpu.map { Thresholds.usage($0.total) } ?? .normal
        case .gpu: s.gpu.map { Thresholds.usage($0.utilization) } ?? .normal
        case .memory: s.memory.map { Thresholds.pressure($0.pressure) } ?? .normal
        case .sensors: s.sensors?.headline.map(Thresholds.temperature) ?? .normal
        case .battery: s.battery.map { Thresholds.health($0.health) } ?? .normal
        case .disk, .network: .normal
        }
    }

    static func symbol(for metric: Metric, in s: MetricsStore) -> String {
        switch metric {
        case .cpu: return "cpu"
        case .gpu: return "display"
        case .memory: return "memorychip"
        case .sensors: return "thermometer.medium"
        case .disk: return "internaldrive"
        case .network: return "arrow.up.arrow.down"
        case .battery:
            guard let b = s.battery else { return "battery.100percent" }
            let step = [0, 25, 50, 75, 100].min { abs($0 - b.percent) < abs($1 - b.percent) } ?? 100
            return b.isCharging ? "battery.100percent.bolt" : "battery.\(step)percent"
        }
    }
}

/// Um NSStatusItem por métrica. Texto via attributedTitle (sem SwiftUI na barra: é o caminho mais barato).
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    let metric: Metric
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let engine: Engine
    private let preferences: Preferences
    private let popover = NSPopover()
    private var alive = true

    init(metric: Metric, engine: Engine, preferences: Preferences, actions: AppActions) {
        self.metric = metric; self.engine = engine; self.preferences = preferences
        super.init()
        item.autosaveName = "pulseglass.\(metric.rawValue)"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.imagePosition = .imageLeading
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)   // sempre escuro, como a Siri
        popover.delegate = self
        popover.contentViewController = NSHostingController(
            rootView: MetricDetailView(metric: metric)
                .environment(engine.store).environment(preferences).environment(actions))
        engine.demand.set(claimID, metrics: [metric])
        render()
    }

    private var claimID: String { "bar.\(metric.rawValue)" }

    func remove() {
        alive = false
        popover.close()
        engine.demand.remove(claimID)
        engine.demand.remove("popover.\(metric.rawValue)")
        NSStatusBar.system.removeStatusItem(item)
    }

    private func render() {
        guard alive, let button = item.button else { return }
        withObservationTracking {
            let store = engine.store
            let symbol = MetricSummary.symbol(for: metric, in: store)
            let text = MetricSummary.value(for: metric, in: store, unit: preferences.temperatureUnit)
            let level = MetricSummary.level(for: metric, in: store)
            if button.image?.accessibilityDescription != symbol {
                let image = NSImage(systemSymbolName: symbol, accessibilityDescription: symbol)
                image?.isTemplate = true
                button.image = image
            }
            let color: NSColor = switch level { case .normal: .labelColor; case .warning: .systemOrange; case .critical: .systemRed }
            button.attributedTitle = NSAttributedString(string: " " + text, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 0, weight: .regular),
                .foregroundColor: color,
                .baselineOffset: 0.5,
            ])
        } onChange: { [weak self] in
            Task { @MainActor in self?.render() }
        }
    }

    @objc private func toggle() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        engine.demand.set("popover.\(metric.rawValue)", metrics: MetricDetailView.needs(metric), fast: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        engine.demand.remove("popover.\(metric.rawValue)")
    }
}
