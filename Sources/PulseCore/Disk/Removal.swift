import Foundation

/// O que pode ser removido. Tudo o mais aparece só para leitura.
public enum RemovalPolicy {
    /// Pastas padrão da pasta pessoal: entra-se nelas para escolher o conteúdo, mas não se remove a pasta.
    static let protectedTopLevel: Set<String> = ["Desktop", "Documents", "Downloads", "Library", "Pictures", "Movies",
                                                 "Music", "Public", "Applications", ".Trash"]

    public static func canRemove(_ path: String, home: String) -> Bool {
        let path = (path as NSString).standardizingPath
        guard !path.contains(".photoslibrary") else { return false }      // biblioteca do Fotos: só pelo app Fotos
        if path.hasPrefix("/Applications/") {
            let rest = path.dropFirst("/Applications/".count)
            return path.hasSuffix(".app") && !rest.contains("/")
        }
        guard path.hasPrefix(home + "/") else { return false }
        let homeURL = URL(fileURLWithPath: home)
        // Exceções que só as recomendações oferecem: caches conhecidos e backups do iPhone.
        if CacheTarget.catalog.contains(where: { $0.folders(home: homeURL).contains { $0.path == path } }) { return true }
        if (path as NSString).deletingLastPathComponent == IPhoneBackups.directory(home: homeURL).path { return true }
        let relative = String(path.dropFirst(home.count + 1))
        if relative == "Library" || relative.hasPrefix("Library/") { return false }
        return !protectedTopLevel.contains(relative)
    }
}

public enum Remover {
    /// Move para o Lixo. Devolve o que não deu para mover.
    public static func trash(_ urls: [URL]) -> [URL] {
        urls.filter { (try? FileManager.default.trashItem(at: $0, resultingItemURL: nil)) == nil }
    }

    /// Apaga de vez. Devolve o que não deu para apagar.
    public static func delete(_ urls: [URL]) -> [URL] {
        urls.filter { (try? FileManager.default.removeItem(at: $0)) == nil }
    }
}
