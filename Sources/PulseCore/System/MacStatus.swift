import Foundation
import IOKit

/// Ritmo de uso da bateria: ciclos por dia desde que o Mac foi configurado.
public struct BatteryPace: Sendable, Equatable {
    public var cycles: Int
    public var days: Int
    public var perDay: Double
    public var perYear: Double { perDay * 365 }

    /// `nil` com menos de um dia de uso (a média ainda não diz nada).
    public init?(cycles: Int, since start: Date, now: Date = .now) {
        let days = Int(now.timeIntervalSince(start) / 86_400)
        guard days >= 1 else { return nil }
        self.cycles = cycles
        self.days = days
        perDay = Double(cycles) / Double(days)
    }

    /// Anos até chegar a `limit` ciclos nesse ritmo (0 se já passou).
    public func years(until limit: Int) -> Int {
        guard limit > cycles, perYear > 0 else { return 0 }
        return Int((Double(limit - cycles) / perYear).rounded())
    }
}

/// Acesso Total ao Disco: não há API pública, então testa a leitura de arquivos que só abrem com ele.
public enum FullDiskAccess {
    public static var probes: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [home + "/Library/Application Support/com.apple.TCC/TCC.db",
                home + "/Library/Safari/Bookmarks.plist",
                "/Library/Application Support/com.apple.TCC/TCC.db"]
    }

    /// `true` liberado, `false` negado, `nil` sem como saber (nenhum arquivo de teste existe).
    public static func isGranted(probes: [String] = probes) -> Bool? {
        for path in probes {
            let fd = open(path, O_RDONLY)
            if fd >= 0 { close(fd); return true }
            if errno == EPERM || errno == EACCES { return false }
        }
        return nil
    }

    /// Ajustes do Sistema › Privacidade e Segurança › Acesso Total ao Disco.
    public static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
}

/// Dados fixos deste Mac para o painel inicial.
public enum MacStatus {
    /// Nome comercial ("MacBook Pro (14-inch, M5 Pro)"); cai no identificador do modelo.
    public static var modelName: String {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        defer { if entry != 0 { IOObjectRelease(entry) } }
        if entry != 0, let data = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Data {
            let name = String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
            if !name.isEmpty { return name }
        }
        return Sysctl.string("hw.model") ?? "Mac"
    }

    public static var systemVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
    }

    /// Quando o assistente de configuração do macOS terminou (o "primeiro dia" deste Mac).
    public static var setupDate: Date? {
        (try? FileManager.default.attributesOfItem(atPath: "/private/var/db/.AppleSetupDone"))?[.creationDate] as? Date
    }

    public static var uptimeSeconds: TimeInterval { ProcessInfo.processInfo.systemUptime }

    public static func uptimeText(seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let (d, h, m) = (minutes / 1440, minutes % 1440 / 60, minutes % 60)
        if d > 0 { return "\(d) \(d == 1 ? "dia" : "dias")" + (h > 0 ? " e \(h) h" : "") }
        if h > 0 { return "\(h) h \(m) min" }
        return "\(m) min"
    }
}
