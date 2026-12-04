import AppKit
import Observation
import SwiftUI
import PulseCore

/// Item único da menu bar (1–2 métricas). O clique abre um NSMenu nativo (fundo do sistema)
/// cujo conteúdo é o `MenuPanel` em SwiftUI, atualizado ao vivo enquanto está aberto.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let engine: Engine
    private let preferences: Preferences
    private let actions: AppActions
    private let menu = NSMenu()
    private var panel: NSHostingView<AnyView>?

    init(engine: Engine, preferences: Preferences, actions: AppActions) {
        self.engine = engine; self.preferences = preferences; self.actions = actions
        super.init()
        item.autosaveName = "pulseglass.main"
        let image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "PulseGlass")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.imagePosition = .imageLeading
        buildMenu()
        item.menu = menu
        renderTitle()
    }

    // MARK: Barra

    private func renderTitle() {
        guard let button = item.button else { return }
        withObservationTracking {
            let metrics = MetricSummary.clampMenuBar(preferences.menuBarMetrics)
            engine.demand.set("bar", metrics: Set(metrics).union(MetricSummary.watched))
            let text = MetricSummary.menuBarTitle(metrics, in: engine.store, unit: preferences.temperatureUnit)
            button.attributedTitle = NSAttributedString(string: " " + text, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 0, weight: .regular),
                .foregroundColor: MetricSummary.alertLevel(in: engine.store).nsColor,
                .baselineOffset: 0.5,
            ])
        } onChange: { [weak self] in
            Task { @MainActor in self?.renderTitle() }
        }
    }

    // MARK: Menu

    private func buildMenu() {
        menu.delegate = self
        let host = NSHostingView(rootView: AnyView(MenuPanel().environment(engine.store).environment(preferences)))
        host.frame.size = host.fittingSize
        let item = NSMenuItem()
        item.view = host
        menu.addItem(item)
        panel = host
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Ajustes…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Sair do PulseGlass", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        engine.demand.set("menu", metrics: Set(Metric.allCases), fast: true)
        if let panel { panel.frame.size = panel.fittingSize }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        engine.demand.remove("menu")
    }

    @objc private func openSettings() { actions.openSettings() }
}

extension Level {
    var nsColor: NSColor {
        switch self { case .normal: .labelColor; case .warning: .systemOrange; case .critical: .systemRed }
    }
}
