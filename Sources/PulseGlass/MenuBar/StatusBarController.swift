import AppKit
import Observation
import SwiftUI
import PulseCore

/// Item único da menu bar (ícone + valor de cada item escolhido). O clique abre um NSMenu nativo (fundo do sistema)
/// cujo conteúdo é o `MenuPanel` em SwiftUI, atualizado ao vivo enquanto está aberto.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let engine: Engine
    private let preferences: Preferences
    private let actions: AppActions
    private let router: PanelRouter
    private let menu = NSMenu()
    private var panel: NSHostingView<AnyView>?

    init(engine: Engine, preferences: Preferences, actions: AppActions, router: PanelRouter) {
        self.engine = engine; self.preferences = preferences; self.actions = actions; self.router = router
        super.init()
        actions.closeMenu = { [weak self] in self?.menu.cancelTracking() }
        item.autosaveName = "pulseglass.main"
        installLabel()
        buildMenu()
        item.menu = menu
        trackDemand()
    }

    // MARK: Barra

    /// Rótulo em SwiftUI dentro do botão: os SF Symbols seguem o tema da menu bar sozinhos.
    private func installLabel() {
        guard let button = item.button else { return }
        let label = NSHostingView(rootView: BarLabel { [weak self] width in self?.item.length = width }
            .environment(engine.store).environment(preferences))
        label.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
    }

    private func trackDemand() {
        withObservationTracking {
            let items = MetricSummary.clampMenuBar(preferences.menuBarMetrics)
            engine.demand.set("bar", metrics: Set(items.map(\.metric)).union(MetricSummary.watched))
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackDemand() }
        }
    }

    // MARK: Menu

    private func buildMenu() {
        menu.delegate = self
        let host = NSHostingView(rootView: AnyView(MenuPanel().environment(engine.store).environment(preferences)
            .environment(router).environment(actions)))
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

    /// Chamado antes de o menu calcular o próprio layout: é aqui que o tamanho do painel precisa estar certo.
    func menuNeedsUpdate(_ menu: NSMenu) { resizePanel() }

    private func resizePanel() {
        guard let panel else { return }
        panel.layoutSubtreeIfNeeded()
        let size = panel.fittingSize
        if panel.frame.size != size { panel.frame.size = size }
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        trackMenuDemand()
        resizePanel()
    }

    /// Com um detalhamento aberto, o painel geral some: só a métrica do cabeçalho continua sendo coletada.
    private func trackMenuDemand(generation: Int? = nil) {
        if generation == nil { menuGeneration += 1 }
        let current = menuGeneration
        withObservationTracking {
            // Nas ferramentas nada do painel aparece; no detalhamento, só a métrica do cabeçalho.
            let metrics: Set<Metric> = switch router.route {
            case nil: Set(Metric.allCases)
            case .process(let detail): [detail.metric]
            default: []
            }
            engine.demand.set("menu", metrics: metrics, fast: true)
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.isMenuOpen, self.menuGeneration == current else { return }
                self.trackMenuDemand(generation: current)
            }
        }
        isMenuOpen = true
    }
    /// Cada abertura do menu invalida a observação da abertura anterior.
    private var menuGeneration = 0
    private var isMenuOpen = false

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        isMenuOpen = false
        menuGeneration += 1
        engine.demand.remove("menu")
        router.go(nil)
    }

    @objc private func openSettings() { actions.openSettings() }
}

/// Conteúdo da menu bar: ícone + valor por item; cor de alerta quando temperatura/memória passam do limite.
struct BarLabel: View {
    var onWidth: (CGFloat) -> Void
    @Environment(MetricsStore.self) private var store
    @Environment(Preferences.self) private var prefs

    var body: some View {
        let alert = MetricSummary.alertLevel(in: store)
        HStack(spacing: 9) {
            ForEach(MetricSummary.clampMenuBar(prefs.menuBarMetrics)) { item in
                HStack(spacing: 4) {
                    if item == .memory {
                        UsageRingIcon(fraction: store.memory?.fraction ?? 0,
                                      level: store.memory.map { Thresholds.pressure($0.pressure) } ?? .normal)
                    } else {
                        Image(systemName: MetricSummary.barSymbol(item, in: store)).font(.system(size: 14, weight: .medium))
                    }
                    Text(MetricSummary.barValue(item, in: store, unit: prefs.temperatureUnit)).monospacedDigit()
                }
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(alert == .normal ? AnyShapeStyle(.primary) : AnyShapeStyle(alert.color(default: .primary)))
        .fixedSize()
        .padding(.horizontal, 6)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { onWidth($0) }
    }
}

/// Ícone de memória da barra (o mesmo do plugin antigo do SwiftBar): anel que enche com o uso,
/// arredondado a 5%; laranja/vermelho quando a pressão sai do normal.
struct UsageRingIcon: View {
    var fraction: Double
    var level: Level

    var body: some View {
        let stepped = (min(max(fraction, 0), 1) * 20).rounded() / 20
        ZStack {
            Circle().stroke(.primary.opacity(0.3), lineWidth: 2)
            Circle()
                .trim(from: 0, to: stepped)
                .stroke(level.color(default: .primary), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 13, height: 13)
    }
}
