import Observation
import PulseCore

/// Mantém um StatusItemController por métrica habilitada nas Preferences.
@MainActor
final class StatusBarController {
    private let engine: Engine
    private let preferences: Preferences
    private let actions: AppActions
    private var items: [StatusItemController] = []

    init(engine: Engine, preferences: Preferences, actions: AppActions) {
        self.engine = engine; self.preferences = preferences; self.actions = actions
        sync()
    }

    private func sync() {
        withObservationTracking {
            let wanted = preferences.menuBarMetrics
            guard wanted != items.map(\.metric) else { return }
            items.forEach { $0.remove() }
            // NSStatusBar insere da direita para a esquerda: cria na ordem inversa.
            items = wanted.reversed().map {
                StatusItemController(metric: $0, engine: engine, preferences: preferences, actions: actions)
            }.reversed()
        } onChange: { [weak self] in
            Task { @MainActor in self?.sync() }
        }
    }
}
