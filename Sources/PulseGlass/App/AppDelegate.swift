import AppKit
import SwiftUI
import Observation
import PulseCore

/// Ações globais expostas para o menu e os ajustes.
@MainActor @Observable
final class AppActions {
    @ObservationIgnored var openSettings: () -> Void = {}
    @ObservationIgnored var closeMenu: () -> Void = {}
    @ObservationIgnored var openToolsWindow: (DiskSpaceModel.Section) -> Void = { _ in }
    func openTool(_ section: DiskSpaceModel.Section) {
        closeMenu()
        openToolsWindow(section)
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
    private lazy var diskSpace = DiskSpaceWindowController(engine: engine, preferences: preferences, actions: actions)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        statusBar = StatusBarController(engine: engine, preferences: preferences, actions: actions, router: router)
        actions.openSettings = { [weak self] in self?.diskSpace.show(.settings) }
        actions.openToolsWindow = { [weak self] section in self?.diskSpace.show(section) }
        engine.start()
        warnIfNotInstalled()
        if CommandLine.arguments.contains("--settings") { actions.openSettings() }
        if let i = CommandLine.arguments.firstIndex(of: "--disk-demo"), i + 2 < CommandLine.arguments.count {
            diskDemo(state: CommandLine.arguments[i + 1], output: CommandLine.arguments[i + 2])
        }
        if let i = CommandLine.arguments.firstIndex(of: "--bench-panel"), i + 1 < CommandLine.arguments.count {
            benchPanel(seconds: Double(CommandLine.arguments[i + 1]) ?? 30)
        }
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            snapshot(to: CommandLine.arguments[i + 1])
        }
    }

    /// ⌘, (menu principal): abre os Ajustes na janela.
    @objc func showSettings() { actions.openSettings() }

    /// Aberto direto do Downloads (o macOS roda uma cópia temporária) ou de um disco montado: abrir ao
    /// iniciar sessão e o Acesso Total ao Disco não ficam valendo. Pede para mover para Aplicativos.
    private func warnIfNotInstalled() {
        let path = Bundle.main.bundlePath
        guard path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/") else { return }
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Mova o PulseGlass para Aplicativos"
        alert.informativeText = "Arraste o PulseGlass para a pasta Aplicativos no Finder e abra de novo por lá. "
            + "Aberto daqui, ele não consegue abrir sozinho ao ligar o Mac nem guardar as permissões."
        alert.addButton(withTitle: "Sair")
        alert.addButton(withTitle: "Continuar assim")
        if alert.runModal() == .alertFirstButtonReturn { NSApp.terminate(nil) }
    }

    /// Dev: abre a janela de disco num estado e grava os números das janelas para captura (nada é removido).
    private func diskDemo(state: String, output: String) {
        let tool: DiskSpaceModel.Section? = ["network": .network, "trash": .trash, "caches": .caches, "home": .home, "settings": .settings, "processes": .processes, "processes-list": .processes][state]
        ProcessTable.demoExpandFirst = state == "processes-list"
        ProcessesView.demoOpenList = state == "processes-list"
        diskSpace.show(tool ?? .overview)
        Task {
            guard let model = diskSpace.model else { return }
            if let tool {
                if tool == .network { diskSpace.tools?.network.start() }
                try? await Task.sleep(for: .seconds(tool == .network ? 9 : tool == .processes ? 12 : 4))
                try? diskSpace.windowNumbers.map(String.init).joined(separator: " ").write(toFile: output, atomically: true, encoding: .utf8)
                return
            }
            if state != "idle" {
                model.start()
                if state == "scanning" { try? await Task.sleep(for: .seconds(6)) }
                while state != "scanning" && model.phase != .ready { try? await Task.sleep(for: .milliseconds(300)) }
            }
            switch state {
            case "explore-root":
                model.section = .explore
                if let home = model.home {
                    for node in home.children.filter(model.canSelect).prefix(2) { model.toggle(node) }
                }
            case "explore":
                model.section = .explore
                if let home = model.home {
                    if let first = home.children.first(where: model.canSelect) { model.toggle(first) }
                    if let folder = home.children.first(where: { $0.isDirectory && !$0.children.isEmpty && model.canSelect($0) == false }) {
                        model.open(folder)
                        if let inner = folder.children.first(where: model.canSelect) { model.toggle(inner) }
                    }
                }
            case "review", "delete", "confirm":
                model.reviewAll()
                if model.review == nil, let home = model.home, let first = home.children.first(where: model.canSelect) {
                    model.toggle(first); model.reviewSelection()
                }
                if state != "review" { model.review?.how = .delete }
                try? await Task.sleep(for: .seconds(1))
                if state == "confirm" { model.confirmingDelete = true }
            default: break
            }
            try? await Task.sleep(for: .seconds(2))
            try? diskSpace.windowNumbers.map(String.init).joined(separator: " ").write(toFile: output, atomically: true, encoding: .utf8)
        }
    }

    /// Dev: painel do menu vivo numa janela fora da tela, coletando como com o menu aberto, e sai (mede CPU).
    private func benchPanel(seconds: Double) {
        engine.demand.set("menu", metrics: Set(Metric.allCases), fast: true)
        let host = NSHostingView(rootView: MenuPanel().environment(engine.store).environment(preferences)
            .environment(router).environment(actions))
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -3000, y: -3000), size: host.frame.size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            NSApp.terminate(nil)
        }
    }

    /// Dev: coleta por alguns segundos, desenha o painel do menu em PNG e sai (verificação visual sem tela).
    private func snapshot(to path: String) {
        engine.demand.set("snapshot", metrics: Set(Metric.allCases), fast: true)
        if let i = CommandLine.arguments.firstIndex(of: "--detail"), i + 1 < CommandLine.arguments.count {
            let name = CommandLine.arguments[i + 1]
            router.go(ProcessDetail(rawValue: name).map(PanelRoute.process))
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
