import AppKit
import SwiftUI
import PulseCore

/// Janela sem borda e transparente que hospeda um widget glass.
@MainActor
final class WidgetWindow: NSPanel {
    var config: WidgetConfig
    var onMoved: ((WidgetWindow) -> Void)?
    var onVisibility: ((WidgetWindow, Bool) -> Void)?

    init(config: WidgetConfig, content: some View) {
        self.config = config
        super.init(contentRect: CGRect(origin: .zero, size: config.size.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        contentView = NSHostingView(rootView: content)
        apply(layer: config.layer)
        NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(moved),
                                               name: NSWindow.didMoveNotification, object: self)
    }

    func apply(layer: WidgetLayer) {
        level = layer == .desktop
            ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            : .floating
    }

    func setEditing(_ editing: Bool) {
        ignoresMouseEvents = !editing
        isMovableByWindowBackground = editing
    }

    override var canBecomeKey: Bool { true }

    @objc private func occlusionChanged() { onVisibility?(self, occlusionState.contains(.visible)) }
    @objc private func moved() { onMoved?(self) }
}

extension NSScreen {
    var displayID: UInt32 { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}
