import AppKit
import Observation
import SwiftUI
import PulseCore

/// Item único da menu bar (1–2 métricas) com um NSMenu nativo: resumo em 4 colunas no topo
/// e seções curtas abaixo. Atualiza ao vivo enquanto o menu está aberto.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let engine: Engine
    private let preferences: Preferences
    private let actions: AppActions
    private let menu = NSMenu()
    private var headers: [String: NSMenuItem] = [:]
    private var lines: [String: [NSMenuItem]] = [:]
    private var isOpen = false

    private static let sectionTitles = ["Processador", "Memória", "Temperaturas", "Bateria", "Disco e rede"]
    private static let width: CGFloat = 300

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
        menu.minimumWidth = Self.width
        let summary = NSMenuItem()
        let host = NSHostingView(rootView: SummaryHeader().environment(engine.store).environment(preferences))
        host.frame = NSRect(x: 0, y: 0, width: Self.width, height: 64)
        summary.view = host
        menu.addItem(summary)
        menu.addItem(.separator())
        for title in Self.sectionTitles {
            let header = NSMenuItem.sectionHeader(title: title)
            menu.addItem(header)
            headers[title] = header
            lines[title] = []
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
            for section in MetricSummary.menuSections(in: engine.store, unit: preferences.temperatureUnit) {
                sync(section)
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.renderMenu() }
        }
    }

    /// Ajusta as linhas da seção no lugar (sem reconstruir o menu, para não piscar com ele aberto).
    private func sync(_ section: MenuSection) {
        guard let header = headers[section.title] else { return }
        var items = lines[section.title] ?? []
        while items.count > section.rows.count { menu.removeItem(items.removeLast()) }
        while items.count < section.rows.count {
            let item = NSMenuItem()
            menu.insertItem(item, at: menu.index(of: items.last ?? header) + 1)
            items.append(item)
        }
        for (item, row) in zip(items, section.rows) { item.attributedTitle = Self.line(row.title, row.value, level: row.level) }
        lines[section.title] = items
    }

    /// "Título ⇥ valor" com o valor alinhado à direita, como nos menus do sistema.
    private static func line(_ title: String, _ value: String, level: Level) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: Self.width - 28)]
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

/// Resumo no topo do menu: CPU, GPU, memória e temperatura com barra de uso.
struct SummaryHeader: View {
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs

    var body: some View {
        HStack(spacing: 14) {
            column(.cpu, store.cpu?.total)
            column(.gpu, store.gpu?.utilization)
            column(.memory, store.memory?.fraction)
            column(.sensors, store.sensors?.headline.map { ($0 - 20) / 80 })
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(width: 300, height: 64)
    }

    private func column(_ metric: Metric, _ fraction: Double?) -> some View {
        let level = MetricSummary.level(for: metric, in: store)
        let color: Color = switch level { case .normal: .accentColor; case .warning: .orange; case .critical: .red }
        return VStack(alignment: .leading, spacing: 3) {
            Text(metric == .sensors ? "Temp." : metric.title).font(.caption).foregroundStyle(.secondary)
            Text(MetricSummary.value(for: metric, in: store, unit: prefs.temperatureUnit))
                .font(.system(size: 16, weight: .semibold)).monospacedDigit()
                .foregroundStyle(level == .normal ? Color.primary : color)
            ProgressView(value: min(max(fraction ?? 0, 0), 1)).progressViewStyle(.linear).tint(color).controlSize(.mini)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
