import AppKit

/// Menu principal só para os atalhos de teclado: app de barra de menus (LSUIElement) não mostra
/// menu no topo da tela, mas sem ele ⌘W, ⌘M, ⌘, e copiar/colar não chegam à janela.
/// ⌘Q fica de fora de propósito: fechar a janela não deve tirar o monitor da barra de menus.
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let main = NSMenu()
        main.addItem(submenu("PulseGlass", [
            item("Ajustes…", #selector(AppDelegate.showSettings), ","),
        ]))
        main.addItem(submenu("Editar", [
            item("Desfazer", Selector(("undo:")), "z"),
            item("Refazer", Selector(("redo:")), "Z"),
            .separator(),
            item("Recortar", #selector(NSText.cut(_:)), "x"),
            item("Copiar", #selector(NSText.copy(_:)), "c"),
            item("Colar", #selector(NSText.paste(_:)), "v"),
            item("Selecionar Tudo", #selector(NSText.selectAll(_:)), "a"),
        ]))
        main.addItem(submenu("Janela", [
            item("Fechar", #selector(NSWindow.performClose(_:)), "w"),
            item("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m"),
        ]))
        return main
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        holder.submenu = menu
        return holder
    }

    /// Sem alvo: a ação segue a cadeia de respostas (campo de texto, janela, app, AppDelegate).
    private static func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        NSMenuItem(title: title, action: action, keyEquivalent: key)
    }
}
