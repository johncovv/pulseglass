import AppKit
import SwiftUI
import PulseCore

@MainActor
final class SettingsWindowController {
    private let window: NSWindow

    init(engine: Engine, preferences: Preferences, actions: AppActions) {
        let host = NSHostingController(rootView: SettingsView().environment(preferences).environment(actions))
        window = NSWindow(contentViewController: host)
        window.title = "Ajustes do PulseGlass"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.center()
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
