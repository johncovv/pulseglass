import AppKit
import Observation
import PulseCore

/// Item único da menu bar (1–2 métricas) com um NSMenu nativo: uma seção por métrica com
/// todos os detalhes. Atualiza ao vivo enquanto o menu está aberto.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let engine: Engine
    private let preferences: Preferences
    private let actions: AppActions
    private let menu = NSMenu()
    private var headers: [Metric: NSMenuItem] = [:]
    private var lines: [Metric: [NSMenuItem]] = [:]
    private var isOpen = false

    /// Ordem das seções do menu.
    private static let order: [Metric] = [.cpu, .gpu, .memory, .sensors, .battery, .disk, .network]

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
        menu.autoenablesItems = false
        for metric in Self.order {
            let header = NSMenuItem.sectionHeader(title: metric == .sensors ? "Temperaturas" : metric.title)
            menu.addItem(header)
            headers[metric] = header
            lines[metric] = []
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Ajustes…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Sair do PulseGlass", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        isOpen = true
        engine.demand.set("menu", metrics: Set(Metric.allCases), fast: true)
        renderMenu()
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        isOpen = false
        engine.demand.remove("menu")
    }

    private func renderMenu() {
        guard isOpen else { return }
        withObservationTracking {
            let store = engine.store, unit = preferences.temperatureUnit
            for metric in Self.order {
                sync(metric, with: MetricSummary.details(for: metric, in: store, unit: unit))
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.renderMenu() }
        }
    }

    /// Ajusta as linhas da seção no lugar (sem reconstruir o menu, para não piscar com ele aberto).
    private func sync(_ metric: Metric, with details: [DetailRow]) {
        guard let header = headers[metric] else { return }
        var items = lines[metric] ?? []
        while items.count > details.count { menu.removeItem(items.removeLast()) }
        while items.count < details.count {
            let item = NSMenuItem()
            menu.insertItem(item, at: menu.index(of: items.last ?? header) + 1)
            items.append(item)
        }
        for (item, row) in zip(items, details) { item.attributedTitle = Self.line(row.title, row.value, level: row.level) }
        lines[metric] = items
    }

    /// "Título ⇥ valor" com o valor alinhado à direita, como nos menus do sistema.
    private static func line(_ title: String, _ value: String, level: Level) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: 250)]
        let text = NSMutableAttributedString(string: title, attributes: [.font: NSFont.menuFont(ofSize: 0), .paragraphStyle: paragraph])
        text.append(NSAttributedString(string: "\t" + value, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
            .foregroundColor: level == .normal ? NSColor.secondaryLabelColor : level.nsColor,
            .paragraphStyle: paragraph,
        ]))
        return text
    }

    @objc private func openSettings() { actions.openSettings() }
}

extension Level {
    var nsColor: NSColor {
        switch self { case .normal: .labelColor; case .warning: .systemOrange; case .critical: .systemRed }
    }
}
