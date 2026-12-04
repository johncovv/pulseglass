import AppKit
import Observation
import PulseCore

/// Ações globais expostas para popovers, widgets e ajustes.
@MainActor @Observable
final class AppActions {
    var isEditing = false
    @ObservationIgnored var openSettings: () -> Void = {}
    @ObservationIgnored var addWidget: (WidgetSize) -> Void = { _ in }
    func toggleEditMode() { isEditing.toggle() }
    func quit() { NSApp.terminate(nil) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = Engine()
    let preferences = Preferences()
    let actions = AppActions()
    private var statusBar: StatusBarController?
    private var widgets: WidgetManager?
    private var settings: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine.intervals = preferences.intervals
        statusBar = StatusBarController(engine: engine, preferences: preferences, actions: actions)
        widgets = WidgetManager(engine: engine, preferences: preferences, actions: actions)
        settings = SettingsWindowController(engine: engine, preferences: preferences, actions: actions)
        actions.openSettings = { [weak self] in self?.settings?.show() }
        actions.addWidget = { [weak self] size in self?.widgets?.add(size: size) }
        observeIntervals()
        engine.start()
    }

    private func observeIntervals() {
        withObservationTracking { engine.intervals = preferences.intervals } onChange: { [weak self] in
            Task { @MainActor in self?.observeIntervals() }
        }
    }
}
