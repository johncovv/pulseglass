import AppKit
import SwiftUI
import Observation
import PulseCore

/// Ações globais expostas para o menu e os ajustes.
@MainActor @Observable
final class AppActions {
    @ObservationIgnored var openSettings: () -> Void = {}
    @ObservationIgnored var closeMenu: () -> Void = {}
    @ObservationIgnored var openDiskSpaceWindow: () -> Void = {}
    func openDiskSpace() {
        closeMenu()
        openDiskSpaceWindow()
    }
    func quit() { NSApp.terminate(nil) }
    func openActivityMonitor() {
        closeMenu()
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = Engine()
    let preferences = Preferences()
    let actions = AppActions()
    let router = PanelRouter()
    private var statusBar: StatusBarController?
    private var settings: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBar = StatusBarController(engine: engine, preferences: preferences, actions: actions, router: router)
        settings = SettingsWindowController(engine: engine, preferences: preferences, actions: actions)
        actions.openSettings = { [weak self] in self?.settings?.show() }
        engine.start()
        if CommandLine.arguments.contains("--settings") { actions.openSettings() }
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            snapshot(to: CommandLine.arguments[i + 1])
        }
    }

    /// Dev: coleta por alguns segundos, desenha o painel do menu em PNG e sai (verificação visual sem tela).
    private func snapshot(to path: String) {
        engine.demand.set("snapshot", metrics: Set(Metric.allCases), fast: true)
        if let i = CommandLine.arguments.firstIndex(of: "--detail"), i + 1 < CommandLine.arguments.count {
            let name = CommandLine.arguments[i + 1]
            router.go(ProcessDetail(rawValue: name).map(PanelRoute.process)
                      ?? ["network": .network, "trash": .trash, "caches": .caches][name])
        }
        Task {
            try? await Task.sleep(for: .seconds(5))
            for scheme in [ColorScheme.dark, .light] {
                let view = MenuPanel().environment(engine.store).environment(preferences)
                    .environment(router).environment(actions)
                    .background(scheme == .dark ? Color(white: 0.16) : Color(white: 0.93))
                    .environment(\.colorScheme, scheme)
                // NSHostingView real (o ImageRenderer não desenha ScrollView nem controles AppKit).
                let host = NSHostingView(rootView: view)
                host.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                host.frame.size = host.fittingSize
                host.layoutSubtreeIfNeeded()
                try? await Task.sleep(for: .milliseconds(300))
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?
                        .write(to: URL(fileURLWithPath: path.replacingOccurrences(of: ".png", with: "-\(scheme == .dark ? "dark" : "light").png")))
                }
            }
            NSApp.terminate(nil)
        }
    }
}
