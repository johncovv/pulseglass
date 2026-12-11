import Darwin
import Foundation

/// O que pode ser removido. Tudo o mais aparece só para leitura.
public enum RemovalPolicy {
    /// Pastas padrão da pasta pessoal: entra-se nelas para escolher o conteúdo, mas não se remove a pasta.
    static let protectedTopLevel: Set<String> = ["Desktop", "Documents", "Downloads", "Library", "Pictures", "Movies",
                                                 "Music", "Public", "Applications", ".Trash"]

    static let libraryMarkers = [".photoslibrary", ".musiclibrary", ".imovielibrary", ".fcpbundle", ".lrcat", ".lrlibrary", ".tvlibrary"]

    public static func canRemove(_ path: String, home: String) -> Bool {
        let path = (path as NSString).standardizingPath
        // Bibliotecas de apps de mídia (Fotos, Música, iMovie, Final Cut, Lightroom): só pelo próprio app.
        guard !libraryMarkers.contains(where: path.contains), !path.hasPrefix(home + "/Music/Music") else { return false }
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
    /// Mesmo volume que `reference` (não remove nada de discos externos ou montagens dentro da pasta pessoal).
    public static func sameVolume(_ url: URL, as reference: URL) -> Bool {
        var a = stat(), b = stat()
        return lstat(url.path, &a) == 0 && lstat(reference.path, &b) == 0 && a.st_dev == b.st_dev
    }

    /// Move para o Lixo. Devolve o que não deu para mover.
    public static func trash(_ urls: [URL], progress: ((Int) -> Void)? = nil) -> [URL] {
        var failed: [URL] = []
        for (i, url) in urls.enumerated() {
            if (try? FileManager.default.trashItem(at: url, resultingItemURL: nil)) == nil { failed.append(url) }
            progress?(i + 1)
        }
        return failed
    }

    /// Apaga de vez. Devolve o que não deu para apagar. `progress` recebe quantos já foram.
    public static func delete(_ urls: [URL], progress: ((Int) -> Void)? = nil) -> [URL] {
        var failed: [URL] = []
        for (i, url) in urls.enumerated() {
            if (try? FileManager.default.removeItem(at: url)) == nil { failed.append(url) }
            progress?(i + 1)
        }
        return failed
    }
}
