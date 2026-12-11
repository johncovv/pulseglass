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

/// Caches de desenvolvimento que as próprias ferramentas recriam quando precisam.
public struct DevCache: Identifiable, Sendable {
    public enum Kind: Sendable { case folders([String]), unavailableSimulators }
    public var id: String
    public var name: String
    public var detail: String
    public var kind: Kind

    public func folders(home: URL) -> [URL] {
        guard case .folders(let paths) = kind else { return [] }
        return paths.map { home.appendingPathComponent($0) }
    }

    public static let catalog: [DevCache] = [
        DevCache(id: "derived", name: "Xcode DerivedData", detail: "Builds intermediários; feche o Xcode antes",
                 kind: .folders(["Library/Developer/Xcode/DerivedData"])),
        DevCache(id: "simulators", name: "Simuladores indisponíveis", detail: "De versões do iOS que não estão mais instaladas",
                 kind: .unavailableSimulators),
        DevCache(id: "simcaches", name: "Caches dos simuladores", detail: "Recriados ao abrir um simulador",
                 kind: .folders(["Library/Developer/CoreSimulator/Caches"])),
        DevCache(id: "npm", name: "npm", detail: "Pacotes baixados; o npm baixa de novo quando precisar", kind: .folders([".npm/_cacache"])),
        DevCache(id: "pnpm", name: "pnpm", detail: "Store de pacotes; projetos já instalados continuam funcionando",
                 kind: .folders(["Library/pnpm/store", "Library/Caches/pnpm"])),
        DevCache(id: "yarn", name: "Yarn", detail: "Pacotes baixados", kind: .folders(["Library/Caches/Yarn"])),
        DevCache(id: "bun", name: "Bun", detail: "Pacotes baixados", kind: .folders([".bun/install/cache"])),
        DevCache(id: "brew", name: "Homebrew", detail: "Downloads de fórmulas já instaladas", kind: .folders(["Library/Caches/Homebrew"])),
        DevCache(id: "gradle", name: "Gradle", detail: "Dependências e builds; feche o Android Studio antes", kind: .folders([".gradle/caches"])),
        DevCache(id: "swiftpm", name: "Swift Package Manager", detail: "Pacotes baixados", kind: .folders(["Library/Caches/org.swift.swiftpm"])),
        DevCache(id: "cocoapods", name: "CocoaPods", detail: "Pods baixados", kind: .folders(["Library/Caches/CocoaPods"])),
        DevCache(id: "pip", name: "pip", detail: "Pacotes Python baixados", kind: .folders(["Library/Caches/pip"])),
        DevCache(id: "go", name: "Go", detail: "Cache de build", kind: .folders(["Library/Caches/go-build"])),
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
