import AppKit
import SwiftUI

/// Ferramentas da janela (teste de rede, Lixo, caches). Vivem só enquanto a janela está aberta.
@MainActor
final class WindowTools {
    let network = NetworkTester()
    let trash = TrashTool()
    let caches = CacheCleaner()
}

/// Janela do PulseGlass (disco e ferramentas). Criada ao abrir e descartada ao fechar:
/// a árvore da análise e as medições não ficam na memória.
@MainActor
final class DiskSpaceWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private(set) var model: DiskSpaceModel?
    private(set) var tools: WindowTools?

    func show(_ section: DiskSpaceModel.Section = .overview) {
        if window == nil { create() }
        model?.section = section
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func create() {
        let model = DiskSpaceModel()
        let tools = WindowTools()
        let host = NSHostingController(rootView: DiskSpaceView().environment(model)
            .environment(tools.network).environment(tools.trash).environment(tools.caches))
        // O tamanho é da janela (a pessoa redimensiona); o conteúdo se adapta e rola, sem a janela crescer sozinha.
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.title = "PulseGlass"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(NSSize(width: 1180, height: 760))
        window.contentMinSize = NSSize(width: 1020, height: 680)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        self.model = model
        self.tools = tools
    }

    func windowWillClose(_ notification: Notification) {
        model?.cancel()
        tools?.network.cancel()
        tools?.caches.stopScan()
        model = nil
        tools = nil
        window = nil
    }

    /// Dev: números das janelas (a principal e as folhas abertas), para capturar só o app.
    var windowNumbers: [Int] {
        var numbers: [Int] = []
        var current = window
        while let w = current { numbers.append(w.windowNumber); current = w.attachedSheet }
        return numbers
    }
}
