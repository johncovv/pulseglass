import AppKit
import SwiftUI

/// Janela Espaço em Disco. Criada ao abrir e descartada ao fechar: a árvore da análise não fica na memória.
@MainActor
final class DiskSpaceWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private(set) var model: DiskSpaceModel?

    func show() {
        if window == nil { create() }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func create() {
        let model = DiskSpaceModel()
        let host = NSHostingController(rootView: DiskSpaceView().environment(model))
        let window = NSWindow(contentViewController: host)
        window.title = "Espaço em Disco"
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
    }

    func windowWillClose(_ notification: Notification) {
        model?.cancel()
        model = nil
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
