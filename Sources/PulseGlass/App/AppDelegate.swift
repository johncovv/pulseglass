import AppKit
import SwiftUI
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
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            snapshot(to: CommandLine.arguments[i + 1])
        }
    }

    /// Dev: coleta por alguns segundos, desenha o painel do menu em PNG e sai (verificação visual sem tela).
    private func snapshot(to path: String) {
        engine.demand.set("snapshot", metrics: Set(Metric.allCases), fast: true)
        Task {
            try? await Task.sleep(for: .seconds(5))
            for scheme in [ColorScheme.dark, .light] {
                let view = MenuPanel().environment(engine.store).environment(preferences)
                    .background(scheme == .dark ? Color(white: 0.16) : Color(white: 0.93))
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                   let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: path.replacingOccurrences(of: ".png", with: "-\(scheme == .dark ? "dark" : "light").png")))
                }
            }
            NSApp.terminate(nil)
        }
    }

    private func observeIntervals() {
        withObservationTracking { engine.intervals = preferences.intervals } onChange: { [weak self] in
            Task { @MainActor in self?.observeIntervals() }
        }
    }
}
