import AppKit
import SwiftUI
import Observation
import PulseCore

@MainActor
final class WidgetManager {
    private let engine: Engine
    private let preferences: Preferences
    private let actions: AppActions
    private var windows: [UUID: WidgetWindow] = [:]

    init(engine: Engine, preferences: Preferences, actions: AppActions) {
        self.engine = engine; self.preferences = preferences; self.actions = actions
        sync()
        observeEditing()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.windows.values.forEach { self?.place($0) } }
        }
    }

    func add(size: WidgetSize) {
        let defaults: [Metric] = switch size {
        case .small: [.cpu]
        case .medium: [.cpu, .memory, .sensors]
        case .large: Metric.allCases
        }
        var config = WidgetConfig(size: size, layer: .desktop, metrics: defaults)
        config.screenID = NSScreen.main?.displayID
        config.relative = CGPoint(x: 0.95, y: 0.95)
        preferences.widgets.append(config)
        actions.isEditing = true
    }

    func remove(id: UUID) { preferences.widgets.removeAll { $0.id == id } }

    func update(_ config: WidgetConfig) {
        guard let i = preferences.widgets.firstIndex(where: { $0.id == config.id }) else { return }
        preferences.widgets[i] = config
    }

    /// Cria/atualiza/fecha janelas para refletir `preferences.widgets`.
    private func sync() {
        withObservationTracking {
            let configs = preferences.widgets
            let ids = Set(configs.map(\.id))
            for (id, window) in windows where !ids.contains(id) {
                window.close(); windows[id] = nil; engine.demand.remove("widget.\(id)")
            }
            for config in configs {
                if let window = windows[config.id] {
                    if window.config.size != config.size || window.config.metrics != config.metrics {
                        window.close(); windows[config.id] = nil
                    } else {
                        window.config = config
                        window.apply(layer: config.layer)
                        continue
                    }
                }
                open(config)
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.sync() }
        }
    }

    private func open(_ config: WidgetConfig) {
        let view = WidgetView(config: config,
                              onRemove: { [weak self] in self?.remove(id: config.id) },
                              onChange: { [weak self] in self?.update($0) })
            .environment(engine.store).environment(preferences).environment(actions)
        let window = WidgetWindow(config: config, content: view)
        window.onMoved = { [weak self] w in self?.saveOrigin(of: w) }
        window.onVisibility = { [weak self] w, visible in
            self?.engine.demand.set("widget.\(w.config.id)", metrics: visible ? Set(w.config.metrics) : [])
        }
        window.setEditing(actions.isEditing)
        place(window)
        window.orderFrontRegardless()
        windows[config.id] = window
        engine.demand.set("widget.\(config.id)", metrics: Set(config.metrics))
    }

    private func place(_ window: WidgetWindow) {
        let screens = NSScreen.screens.map { (id: $0.displayID, frame: $0.visibleFrame) }
        let origin = WidgetPlacement.origin(relative: window.config.relative, size: window.config.size.size,
                                            screenID: window.config.screenID, screens: screens)
        window.setFrameOrigin(origin)
    }

    private func saveOrigin(of window: WidgetWindow) {
        guard actions.isEditing, let screen = window.screen else { return }
        var config = window.config
        config.screenID = screen.displayID
        config.relative = WidgetPlacement.relative(origin: window.frame.origin, size: config.size.size, screen: screen.visibleFrame)
        window.config = config
        update(config)
    }

    private func observeEditing() {
        withObservationTracking {
            let editing = actions.isEditing
            windows.values.forEach { $0.setEditing(editing) }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeEditing() }
        }
    }
}
