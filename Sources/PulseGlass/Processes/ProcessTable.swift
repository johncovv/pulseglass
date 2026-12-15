import AppKit
import Observation
import PulseCore

/// Dados da tela de Processamento: apps (com os processos de cada um) a cada 2 s e o último minuto
/// de cada núcleo. Só coleta enquanto a tela está aberta (`run()` vive no `.task` da view).
@MainActor @Observable
final class ProcessTable {
    enum Column { case name, cpu, memory, gpu, disk }

    /// Uma linha: um app (processos somados) ou, aberto, cada processo dele.
    struct Row: Identifiable, Equatable {
        var id: String
        var name: String
        var detail: String
        var bundlePath: String?
        var pid: Int32?
        var cpu: Double             // fração da máquina inteira
        var memory: UInt64
        var gpu: Double
        var diskRead: Double
        var diskWrite: Double
        var children: [Row] = []
        var disk: Double { diskRead + diskWrite }
    }

    static let historyLength = 60
    /// Dev: abre o primeiro app com vários processos (captura de tela).
    static var demoExpandFirst = false
    static let rowLimit = 80

    var sort: Column = .cpu { didSet { refresh() } }
    var query = "" { didSet { refresh() } }
    /// Apps abertos na árvore (mostram os processos).
    var expanded: Set<String> = []
    /// `nil` até a segunda amostra (a CPU é uma taxa entre duas leituras).
    private(set) var processes: [ProcessUsage]? { didSet { refresh() } }
    private(set) var rows: [Row] = []
    private(set) var matchingCount = 0
    private(set) var appCount = 0
    /// Os apps que mais usam CPU agora (cartão da página principal; não depende da busca nem da ordem).
    private(set) var topByCPU: [Row] = []
    private(set) var coreHistory: [RingBuffer] = []
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    /// Apps abertos por linha (para Sair/Forçar), lidos uma vez por atualização.
    @ObservationIgnored private var running: [String: NSRunningApplication] = [:]

    func run() async {
        let sampler = ProcessSampler()
        _ = await sampler.table()
        try? await Task.sleep(for: .seconds(1))
        while !Task.isCancelled {
            if let rows = await sampler.table(), !Task.isCancelled { processes = rows }
            try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(300))
        }
    }

    func record(cores: [Double]) {
        if coreHistory.count != cores.count {
            coreHistory = cores.map { _ in RingBuffer(capacity: Self.historyLength) }
        }
        for (i, value) in cores.enumerated() { coreHistory[i].append(value) }
    }

    func toggle(_ row: Row) {
        if expanded.contains(row.id) { expanded.remove(row.id) } else { expanded.insert(row.id) }
    }

    /// Monta a árvore uma vez por amostra ou mudança de ordem/busca (não a cada redesenho).
    private func refresh() {
        guard let processes else { rows = []; matchingCount = 0; appCount = 0; topByCPU = []; return }
        let byApp = Dictionary(grouping: processes, by: \.app)
        appCount = byApp.count
        let names = Dictionary(grouping: byApp.keys, by: \.name)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var all: [Row] = byApp.map { app, members in
            let children = members.map { p in
                Row(id: "pid:\(p.pid)", name: p.name, detail: "PID \(p.pid)", bundlePath: app.bundlePath, pid: p.pid,
                    cpu: p.cpu, memory: p.memory, gpu: p.gpu, diskRead: p.diskRead, diskWrite: p.diskWrite)
            }.sorted(by: order)
            var detail = members.count == 1 ? "PID \(members[0].pid)" : "\(members.count) processos"
            // Dois apps com o mesmo nome (o instalado e uma cópia de build) ganham a pasta de cada um.
            if (names[app.name]?.count ?? 0) > 1, let path = app.bundlePath {
                let folder = (path as NSString).deletingLastPathComponent
                detail += " · " + (folder.hasPrefix(home) ? "~" + folder.dropFirst(home.count) : folder)
            }
            return Row(id: app.bundlePath ?? "exe:" + app.name, name: app.name, detail: detail, bundlePath: app.bundlePath,
                       pid: members.count == 1 ? members[0].pid : nil,
                       cpu: children.reduce(0) { $0 + $1.cpu }, memory: children.reduce(0) { $0 + $1.memory },
                       gpu: children.reduce(0) { $0 + $1.gpu }, diskRead: children.reduce(0) { $0 + $1.diskRead },
                       diskWrite: children.reduce(0) { $0 + $1.diskWrite }, children: members.count > 1 ? children : [])
        }
        topByCPU = Array(all.sorted { ($0.cpu, $0.memory) > ($1.cpu, $1.memory) }.prefix(5))
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            all = all.compactMap { row in
                if row.name.localizedCaseInsensitiveContains(q) { return row }
                // Achou só num processo: mostra o app com os processos que batem.
                let hits = row.children.filter { $0.name.localizedCaseInsensitiveContains(q) }
                guard !hits.isEmpty else { return nil }
                var row = row
                row.children = hits
                return row
            }
        }
        matchingCount = all.count
        all.sort(by: order)
        rows = Array(all.prefix(Self.rowLimit))
        running = runningApps(for: rows)
        if Self.demoExpandFirst, expanded.isEmpty, let first = rows.first(where: { !$0.children.isEmpty }) { expanded.insert(first.id) }
    }

    private func order(_ a: Row, _ b: Row) -> Bool {
        switch sort {
        case .name: a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        case .cpu: (a.cpu, a.memory) > (b.cpu, b.memory)
        case .memory: a.memory > b.memory
        case .gpu: (a.gpu, a.cpu) > (b.gpu, b.cpu)
        case .disk: (a.disk, a.cpu) > (b.disk, b.cpu)
        }
    }

    func icon(for row: Row) -> NSImage? {
        guard let path = row.bundlePath else { return nil }
        if let cached = icons[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        icons[path] = image
        return image
    }

    /// App aberto que dá para fechar (só linhas de app).
    func runningApp(for row: Row) -> NSRunningApplication? { running[row.id] }

    private func runningApps(for rows: [Row]) -> [String: NSRunningApplication] {
        let me = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter { $0.processIdentifier != me && $0.bundleURL != nil }
        let byPath = Dictionary(apps.compactMap { app in app.bundleURL.map { ($0.path, app) } }, uniquingKeysWith: { a, _ in a })
        var result: [String: NSRunningApplication] = [:]
        for row in rows { if let path = row.bundlePath { result[row.id] = byPath[path] } }
        return result
    }
}
