import Darwin
import Foundation

public enum DiskUsage {
    /// Espaço que apagar a pasta realmente libera: soma dos blocos dos arquivos sem outros hardlinks
    /// (a store do pnpm é ligada por hardlink aos projetos; esses blocos continuariam em uso).
    public static func allocatedSize(of url: URL) -> Int64 {
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [],
                                                          errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        var info = stat()
        var visited = 0
        for case let file as URL in walker where lstat(file.path, &info) == 0 {
            visited += 1
            if visited % 2_000 == 0, Task.isCancelled { break }
            if info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1 { total += Int64(info.st_blocks) * 512 }
        }
        return total
    }

    /// Apaga tudo dentro da pasta e mantém a pasta (as ferramentas esperam que ela exista).
    public static func removeContents(of url: URL) throws {
        for item in try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
            try? FileManager.default.removeItem(at: item)
        }
    }
}

/// Caches que os próprios apps e ferramentas recriam quando precisam. Só pastas conhecidas, nunca a
/// `~/Library/Caches` inteira nem pastas de apps sandbox (o macOS pediria permissão para ler dados de outro app).
public struct CacheTarget: Identifiable, Sendable {
    public enum Kind: Sendable { case folders([String]), unavailableSimulators }
    public enum Section: Sendable { case apps, development }
    public var id: String
    public var name: String
    public var detail: String
    public var section: Section
    /// App que precisa estar fechado para limpar com segurança.
    public var bundleID: String?
    public var kind: Kind

    public func folders(home: URL) -> [URL] {
        guard case .folders(let paths) = kind else { return [] }
        return paths.map { home.appendingPathComponent($0) }
    }

    private static func app(_ id: String, _ name: String, _ detail: String, _ bundleID: String, _ paths: [String]) -> CacheTarget {
        CacheTarget(id: id, name: name, detail: detail, section: .apps, bundleID: bundleID, kind: .folders(paths))
    }

    private static func dev(_ id: String, _ name: String, _ detail: String, _ paths: [String], bundleID: String? = nil) -> CacheTarget {
        CacheTarget(id: id, name: name, detail: detail, section: .development, bundleID: bundleID, kind: .folders(paths))
    }

    public static let catalog: [CacheTarget] = [
        app("chrome", "Google Chrome", "Cache do navegador", "com.google.Chrome", ["Library/Caches/Google/Chrome"]),
        app("edge", "Microsoft Edge", "Cache do navegador", "com.microsoft.edgemac", ["Library/Caches/Microsoft Edge"]),
        app("brave", "Brave", "Cache do navegador", "com.brave.Browser", ["Library/Caches/BraveSoftware"]),
        app("firefox", "Firefox", "Cache do navegador", "org.mozilla.firefox", ["Library/Caches/Firefox"]),
        app("spotify", "Spotify", "Músicas em cache; baixa de novo ao tocar", "com.spotify.client",
            ["Library/Caches/com.spotify.client", "Library/Application Support/Spotify/PersistentCache"]),
        app("slack", "Slack", "Cache de mensagens e imagens", "com.tinyspeck.slackmacgap",
            ["Library/Application Support/Slack/Cache", "Library/Application Support/Slack/Code Cache",
             "Library/Application Support/Slack/Service Worker/CacheStorage"]),
        app("discord", "Discord", "Cache de mensagens e imagens", "com.hnc.Discord",
            ["Library/Application Support/discord/Cache", "Library/Application Support/discord/Code Cache"]),
        app("vscode", "Visual Studio Code", "Cache do editor", "com.microsoft.VSCode",
            ["Library/Application Support/Code/Cache", "Library/Application Support/Code/CachedData"]),
        dev("derived", "Xcode DerivedData", "Builds intermediários", ["Library/Developer/Xcode/DerivedData"], bundleID: "com.apple.dt.Xcode"),
        CacheTarget(id: "simulators", name: "Simuladores indisponíveis", detail: "De versões do iOS que não estão mais instaladas",
                    section: .development, bundleID: nil, kind: .unavailableSimulators),
        dev("simcaches", "Caches dos simuladores", "Recriados ao abrir um simulador", ["Library/Developer/CoreSimulator/Caches"]),
        dev("npm", "npm", "Pacotes baixados", [".npm/_cacache"]),
        dev("pnpm", "pnpm", "Store de pacotes; projetos instalados continuam funcionando", ["Library/pnpm/store", "Library/Caches/pnpm"]),
        dev("yarn", "Yarn", "Pacotes baixados", ["Library/Caches/Yarn"]),
        dev("bun", "Bun", "Pacotes baixados", [".bun/install/cache"]),
        dev("brew", "Homebrew", "Downloads de fórmulas instaladas", ["Library/Caches/Homebrew"]),
        dev("gradle", "Gradle", "Dependências e builds", [".gradle/caches"], bundleID: "com.google.android.studio"),
        dev("swiftpm", "Swift Package Manager", "Pacotes baixados", ["Library/Caches/org.swift.swiftpm"]),
        dev("cocoapods", "CocoaPods", "Pods baixados", ["Library/Caches/CocoaPods"]),
        dev("pip", "pip", "Pacotes Python baixados", ["Library/Caches/pip"]),
        dev("go", "Go", "Cache de build", ["Library/Caches/go-build"]),
    ]

    public static func unavailableSimulators(fromJSON data: Data) -> [String] {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let runtimes = json["devices"] as? [String: [[String: Any]]] else { return [] }
        return runtimes.values.flatMap { $0 }.filter { ($0["isAvailable"] as? Bool) == false }.compactMap { $0["udid"] as? String }
    }

    /// Pastas que o item ocupa agora (simuladores: uma por aparelho indisponível).
    public func currentFolders(home: URL) -> [URL] {
        switch kind {
        case .folders: return folders(home: home).filter { FileManager.default.fileExists(atPath: $0.path) }
        case .unavailableSimulators:
            guard let data = Shell.output("/usr/bin/xcrun", ["simctl", "list", "devices", "unavailable", "-j"]) else { return [] }
            let devices = home.appendingPathComponent("Library/Developer/CoreSimulator/Devices")
            return Self.unavailableSimulators(fromJSON: data).map { devices.appendingPathComponent($0) }
        }
    }

    public func clean(home: URL) {
        switch kind {
        case .folders: currentFolders(home: home).forEach { try? DiskUsage.removeContents(of: $0) }
        case .unavailableSimulators: _ = Shell.output("/usr/bin/xcrun", ["simctl", "delete", "unavailable"])
        }
    }
}

public enum Trash {
    public static var url: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash") }

    public static func itemCount() -> Int? {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.filter { $0 != ".DS_Store" }.count
    }

    /// Pelo Finder: esvazia também o lixo de discos externos (o macOS pede permissão de automação na 1ª vez).
    public static func empty() -> Bool {
        Shell.output("/usr/bin/osascript", ["-e", "tell application \"Finder\" to empty trash"]) != nil
    }
}

enum Shell {
    /// Roda e devolve a saída; `nil` se falhar. Chame fora da main thread.
    static func output(_ path: String, _ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }
}
