import CoreServices
import Foundation

/// Arquivos da pasta Downloads que provavelmente não fazem mais falta.
public enum OldDownloads {
    public static let minAge: TimeInterval = 90 * 86_400
    /// Instalador baixado há pouco ainda pode estar para ser usado.
    public static let installerMinAge: TimeInterval = 7 * 86_400
    static let installers: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip"]

    public struct Item: Sendable, Equatable {
        public var url: URL
        public var size: Int64
        public var lastUse: Date?
        public var isInstaller: Bool
    }

    public static func isInstaller(_ name: String) -> Bool { installers.contains((name as NSString).pathExtension.lowercased()) }

    /// Instalador com mais de uma semana (sobra depois de instalar) ou qualquer item sem uso há 90 dias.
    public static func isCandidate(name: String, lastUse: Date?, now: Date) -> Bool {
        guard !name.hasPrefix("."), let lastUse else { return false }
        return now.timeIntervalSince(lastUse) >= (isInstaller(name) ? installerMinAge : minAge)
    }

    /// Data mais recente de uso: a do próprio item e, numa pasta, a do arquivo mais novo dentro dela
    /// (editar um arquivo não muda a data da pasta que o contém).
    static func lastUse(of url: URL, keys: [URLResourceKey]) -> Date? {
        func dates(_ u: URL) -> [Date] {
            let v = try? u.resourceValues(forKeys: Set(keys))
            return [v?.contentAccessDate, v?.contentModificationDate, v?.addedToDirectoryDate].compactMap { $0 }
        }
        var newest = dates(url).max()
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
           let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants]) {
            var visited = 0
            for case let inner as URL in walker {
                visited += 1
                if visited > 5_000 { break }
                if let d = dates(inner).max(), d > (newest ?? .distantPast) { newest = d }
            }
        }
        return newest
    }

    public static func find(in directory: URL, now: Date) -> [Item] {
        let keys: [URLResourceKey] = [.contentAccessDateKey, .contentModificationDateKey, .addedToDirectoryDateKey]
        guard let entries = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) else { return [] }
        return entries.compactMap { url in
            let lastUse = lastUse(of: url, keys: keys)
            let name = url.lastPathComponent
            guard isCandidate(name: name, lastUse: lastUse, now: now) else { return nil }
            return Item(url: url, size: DiskScanner.size(of: url), lastUse: lastUse, isInstaller: isInstaller(name))
        }
        .filter { $0.size > 0 }
        .sorted { $0.size > $1.size }
    }
}

/// Apps grandes que não são abertos há meses.
public enum UnusedApps {
    public static let minAge: TimeInterval = 90 * 86_400
    public static let minSize: Int64 = 500_000_000

    public struct Item: Sendable, Equatable {
        public var url: URL
        public var size: Int64
        public var lastUsed: Date?
    }

    /// `nil` = nunca aberto (ex.: apps que vieram instalados).
    public static func isUnused(lastUsed: Date?, now: Date) -> Bool {
        guard let lastUsed else { return true }
        return now.timeIntervalSince(lastUsed) >= minAge
    }

    /// Data de último uso pelo Spotlight; sem índice, a data de acesso do pacote.
    public static func lastUsed(_ url: URL) -> Date? {
        if let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL),
           let date = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date { return date }
        return try? url.resourceValues(forKeys: [.contentAccessDateKey]).contentAccessDate
    }

    /// Candidatos a partir dos filhos já medidos de /Applications; `running` = caminhos de apps abertos agora.
    public static func find(in applications: DiskNode, running: Set<String>, now: Date) -> [Item] {
        applications.children
            .filter { $0.name.hasSuffix(".app") && $0.size >= minSize && !running.contains($0.path) }
            .compactMap { node in
                let url = URL(fileURLWithPath: node.path)
                let used = lastUsed(url)
                return isUnused(lastUsed: used, now: now) ? Item(url: url, size: node.size, lastUsed: used) : nil
            }
    }
}

/// Backups locais do iPhone/iPad (o macOS só deixa ler com Acesso Total ao Disco).
public enum IPhoneBackups {
    public struct Info: Sendable, Equatable {
        public var device: String
        /// Identifica o aparelho (dois aparelhos podem ter o mesmo nome, ex.: "iPhone").
        public var identifier: String
        public var date: Date?
        public init(device: String, identifier: String, date: Date?) { self.device = device; self.identifier = identifier; self.date = date }
    }

    public struct Item: Sendable, Equatable {
        public var url: URL
        public var info: Info
        public var size: Int64
        /// O backup mais novo de cada aparelho: aparece, mas não vem marcado.
        public var isNewest: Bool
        public init(url: URL, info: Info, size: Int64, isNewest: Bool) { self.url = url; self.info = info; self.size = size; self.isNewest = isNewest }
    }

    public static func directory(home: URL) -> URL {
        home.appendingPathComponent("Library/Application Support/MobileSync/Backup")
    }

    public static func info(from plist: [String: Any]) -> Info? {
        guard let device = plist["Device Name"] as? String ?? plist["Display Name"] as? String else { return nil }
        let identifier = plist["Target Identifier"] as? String ?? plist["Unique Identifier"] as? String ?? device
        return Info(device: device, identifier: identifier, date: plist["Last Backup Date"] as? Date)
    }

    public static func find(home: URL) -> [Item] {
        guard let folders = try? FileManager.default.contentsOfDirectory(at: directory(home: home), includingPropertiesForKeys: nil) else { return [] }
        let found: [Item] = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("Info.plist")),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  var info = info(from: plist) else { return nil }
            if plist["Target Identifier"] == nil && plist["Unique Identifier"] == nil { info.identifier = folder.lastPathComponent }
            return Item(url: folder, info: info, size: DiskScanner.size(of: folder), isNewest: false)
        }
        return markNewest(found).sorted { $0.size > $1.size }
    }

    /// Marca o backup mais novo de cada aparelho (pelo identificador, não pelo nome).
    public static func markNewest(_ items: [Item]) -> [Item] {
        let newest = Dictionary(grouping: items, by: \.info.identifier).compactMapValues { group in
            group.max { ($0.info.date ?? .distantPast) < ($1.info.date ?? .distantPast) }?.url
        }
        return items.map { var item = $0; item.isNewest = newest[item.info.identifier] == item.url; return item }
    }
}
