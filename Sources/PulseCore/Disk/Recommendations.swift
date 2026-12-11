import CoreServices
import Foundation

/// Arquivos da pasta Downloads que provavelmente não fazem mais falta.
public enum OldDownloads {
    public static let minAge: TimeInterval = 90 * 86_400
    static let installers: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip"]

    public struct Item: Sendable, Equatable {
        public var url: URL
        public var size: Int64
        public var lastUse: Date?
        public var isInstaller: Bool
    }

    public static func isInstaller(_ name: String) -> Bool { installers.contains((name as NSString).pathExtension.lowercased()) }

    /// Instalador (já usado ou não, sobra depois de instalar) ou sem uso há 90 dias.
    public static func isCandidate(name: String, lastUse: Date?, now: Date) -> Bool {
        guard !name.hasPrefix(".") else { return false }
        if isInstaller(name) { return true }
        guard let lastUse else { return false }
        return now.timeIntervalSince(lastUse) >= minAge
    }

    public static func find(in directory: URL, now: Date) -> [Item] {
        let keys: [URLResourceKey] = [.contentAccessDateKey, .contentModificationDateKey, .addedToDirectoryDateKey]
        guard let entries = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) else { return [] }
        return entries.compactMap { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            let lastUse = [values?.contentAccessDate, values?.contentModificationDate, values?.addedToDirectoryDate].compactMap { $0 }.max()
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
        public var date: Date?
    }

    public struct Item: Sendable, Equatable {
        public var url: URL
        public var info: Info
        public var size: Int64
        /// O backup mais novo de cada aparelho: aparece, mas não vem marcado.
        public var isNewest: Bool
    }

    public static func directory(home: URL) -> URL {
        home.appendingPathComponent("Library/Application Support/MobileSync/Backup")
    }

    public static func info(from plist: [String: Any]) -> Info? {
        guard let device = plist["Device Name"] as? String ?? plist["Display Name"] as? String else { return nil }
        return Info(device: device, date: plist["Last Backup Date"] as? Date)
    }

    public static func find(home: URL) -> [Item] {
        guard let folders = try? FileManager.default.contentsOfDirectory(at: directory(home: home), includingPropertiesForKeys: nil) else { return [] }
        let found: [Item] = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("Info.plist")),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let info = info(from: plist) else { return nil }
            return Item(url: folder, info: info, size: DiskScanner.size(of: folder), isNewest: false)
        }
        let newest = Dictionary(grouping: found, by: \.info.device).compactMapValues { items in
            items.max { ($0.info.date ?? .distantPast) < ($1.info.date ?? .distantPast) }?.url
        }
        return found.map { var item = $0; item.isNewest = newest[item.info.device] == item.url; return item }
            .sorted { $0.size > $1.size }
    }
}
