import AppKit
import Observation
import PulseCore

/// Ações globais expostas para o menu e os ajustes.
@MainActor @Observable
final class AppActions {
    @ObservationIgnored var openSettings: () -> Void = {}
    func quit() { NSApp.terminate(nil) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = Engine()
    let preferences = Preferences()
    let actions = AppActions()
    private var statusBar: StatusBarController?
    private var settings: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.intervals = preferences.intervals
        statusBar = StatusBarController(engine: engine, preferences: preferences, actions: actions)
        settings = SettingsWindowController(engine: engine, preferences: preferences, actions: actions)
        actions.openSettings = { [weak self] in self?.settings?.show() }
        observeIntervals()
        engine.start()
        if CommandLine.arguments.contains("--settings") { actions.openSettings() }
    }

    private func observeIntervals() {
        withObservationTracking { engine.intervals = preferences.intervals } onChange: { [weak self] in
            Task { @MainActor in self?.observeIntervals() }
        }
    }
}
