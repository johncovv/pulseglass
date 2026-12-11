import AppKit
import Observation
import PulseCore

/// Telas do menu além do painel geral (as ferramentas ficam na janela do PulseGlass).
enum PanelRoute: Equatable {
    case process(ProcessDetail)
    var processDetail: ProcessDetail? { if case .process(let d) = self { d } else { nil } }
}

/// Navegação do menu: abrir uma tela liga a coleta dela; voltar ou fechar o menu desliga.
@MainActor @Observable
final class PanelRouter {
    private(set) var route: PanelRoute?
    @ObservationIgnored let processes = ProcessMonitor()

    func go(_ route: PanelRoute?) {
        guard route != self.route else { return }
        self.route = route
        processes.show(route?.processDetail)
    }
}

/// Teste de rede ao vivo: pesado só durante os ~25 s do teste; o resultado fica guardado até a próxima vez.
@MainActor @Observable
final class NetworkTester {
    enum State: Equatable { case idle, running, done(NetworkQualityResult), failed }
    private(set) var state: State = .idle
    private(set) var phase: NetworkQuality.Phase = .download
    /// Início da fase atual (o progresso é estimado pela fase real e pela duração típica dela).
    private(set) var phaseStart = Date()
    private(set) var live = NetworkQuality.Live(downloadMbps: 0, uploadMbps: 0)
    private(set) var downloadHistory: [Double] = []
    private(set) var uploadHistory: [Double] = []
    @ObservationIgnored private var task: Task<Void, Never>?

    var currentMbps: Double { phase == .download ? live.downloadMbps : live.uploadMbps }

    func start() {
        guard state != .running else { return }
        state = .running
        phase = .download
        phaseStart = .now
        live = .init(downloadMbps: 0, uploadMbps: 0)
        downloadHistory = []
        uploadHistory = []
        task = Task { [weak self] in
            let result = await NetworkQuality.runLive { live, phase in
                Task { @MainActor in self?.receive(live, phase) }
            }
            guard let self, self.state == .running else { return }
            self.state = result.map { .done($0) } ?? .failed
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if state == .running { state = .idle }
    }

    private func receive(_ live: NetworkQuality.Live, _ phase: NetworkQuality.Phase) {
        guard state == .running else { return }
        if phase != self.phase { self.phase = phase; phaseStart = .now }
        self.live = live
        if phase == .download { downloadHistory.append(live.downloadMbps) } else { uploadHistory.append(live.uploadMbps) }
    }
}

/// Lixo: mede item por item (com progresso) e esvazia apagando item por item (com progresso real).
@MainActor @Observable
final class TrashTool {
    struct Entry: Sendable { var url: URL; var size: Int64? }
    private(set) var entries: [Entry]?
    private(set) var isEmptying = false
    private(set) var emptied = 0
    private(set) var freedBytes: Int64 = 0
    private(set) var failed = 0
    private(set) var lastFreed: Int64?
    @ObservationIgnored private var task: Task<Void, Never>?

    var measured: Int { entries?.filter { $0.size != nil }.count ?? 0 }
    var isMeasuring: Bool { entries.map { $0.contains { $0.size == nil } } ?? true }
    var bytes: Int64 { entries?.compactMap(\.size).reduce(0, +) ?? 0 }
    var count: Int { entries?.count ?? 0 }

    func refresh() {
        guard !isEmptying else { return }
        task?.cancel()
        entries = nil
        let trash = Trash.url
        task = Task { [weak self] in
            let urls = await Task.detached { (try? FileManager.default.contentsOfDirectory(at: trash, includingPropertiesForKeys: nil)) ?? [] }.value
                .filter { $0.lastPathComponent != ".DS_Store" }
            guard let self, !Task.isCancelled else { return }
            self.entries = urls.map { Entry(url: $0) }
            for (i, url) in urls.enumerated() {
                let size = await Task.detached(priority: .utility) { DiskScanner.size(of: url) }.value
                guard !Task.isCancelled, i < (self.entries?.count ?? 0) else { return }
                self.entries?[i].size = size
            }
        }
    }

    func empty() {
        guard !isEmptying, let entries, !entries.isEmpty else { return }
        task?.cancel()
        isEmptying = true
        emptied = 0
        freedBytes = 0
        failed = 0
        lastFreed = nil
        let items = entries
        task = Task { [weak self] in
            var failures = 0
            for item in items {
                let ok = await Task.detached(priority: .userInitiated) { Remover.delete([item.url]).isEmpty }.value
                guard let self else { return }
                self.emptied += 1
                if ok { self.freedBytes += item.size ?? 0 } else { failures += 1 }
            }
            guard let self else { return }
            self.isEmptying = false
            self.failed = failures
            self.lastFreed = self.freedBytes
            self.refresh()
        }
    }
}

/// Mede os caches só quando a tela abre; apaga só o que foi marcado. Cache de app aberto fica de fora.
@MainActor @Observable
final class CacheCleaner {
    struct Row: Identifiable {
        var cache: CacheTarget
        var bytes: Int64?          // nil = medindo
        var selected = true
        /// O app dono do cache está aberto: limpar agora poderia corromper o que ele está usando.
        var appIsOpen = false
        var id: String { cache.id }
    }
    private(set) var rows: [Row] = []
    private(set) var isCleaning = false
    private(set) var freed: Int64?
    /// Progresso real da limpeza: pastas já apagadas de quantas.
    private(set) var cleanedCount = 0
    private(set) var cleaningTotal = 0
    private(set) var cleanedBytes: Int64 = 0
    var measuredCount: Int { rows.filter { $0.bytes != nil }.count }
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    private let home = FileManager.default.homeDirectoryForCurrentUser

    var selectedBytes: Int64 { rows.filter(\.selected).compactMap(\.bytes).reduce(0, +) }
    var totalBytes: Int64 { rows.compactMap(\.bytes).reduce(0, +) }
    var isScanning: Bool { rows.contains { $0.bytes == nil } }
    /// Caches vazios somem assim que são medidos (não esperam o fim da medição).
    var visibleRows: [Row] { rows.filter { ($0.bytes ?? .max) >= 1_000_000 } }
    func rows(in section: CacheTarget.Section) -> [Row] { visibleRows.filter { $0.cache.section == section } }

    func scan() {
        scanTask?.cancel()
        freed = nil
        let home = self.home
        // Só aparecem os caches que existem nesta máquina.
        rows = CacheTarget.catalog.filter { cache in
            if case .folders = cache.kind { return !cache.currentFolders(home: home).isEmpty }
            return FileManager.default.fileExists(atPath: "/Applications/Xcode.app")
        }.map { cache in
            let open = cache.bundleID.map { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty } ?? false
            return Row(cache: cache, selected: !open, appIsOpen: open)
        }
        scanTask = Task { [weak self] in
            await withTaskGroup(of: (String, Int64).self) { group in
                for row in self?.rows ?? [] {
                    let cache = row.cache
                    group.addTask(priority: .utility) {
                        // Só o que apagar libera de fato (hardlinks da store do pnpm continuam nos projetos).
                        (cache.id, cache.currentFolders(home: home).reduce(0) { $0 + DiskUsage.allocatedSize(of: $1) })
                    }
                }
                for await (id, bytes) in group {
                    guard let self, !Task.isCancelled, let i = self.rows.firstIndex(where: { $0.id == id }) else { continue }
                    self.rows[i].bytes = bytes
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.rows.removeAll { ($0.bytes ?? 0) < 1_000_000 }
            self.rows.sort { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        }
    }

    func stopScan() { scanTask?.cancel(); scanTask = nil }

    func toggle(_ id: String) {
        if let i = rows.firstIndex(where: { $0.id == id }), !rows[i].appIsOpen { rows[i].selected.toggle() }
    }

    func clean() {
        guard !isCleaning else { return }
        // O app pode ter sido aberto depois da medição: confere de novo agora.
        for i in rows.indices {
            if let id = rows[i].cache.bundleID, !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
                rows[i].appIsOpen = true
                rows[i].selected = false
            }
        }
        let chosen = rows.filter(\.selected)
        let home = self.home
        isCleaning = true
        cleanedCount = 0
        cleanedBytes = 0
        cleaningTotal = chosen.count
        Task { [weak self] in
            for row in chosen {
                await Task.detached(priority: .userInitiated) { row.cache.clean(home: home) }.value
                guard let self else { return }
                self.cleanedCount += 1
                self.cleanedBytes += row.bytes ?? 0
            }
            guard let self else { return }
            let total = self.cleanedBytes
            self.isCleaning = false
            self.scan()
            self.freed = total
        }
    }
}

extension AppUsage {
    /// App de interface que pode receber "Sair" (processos soltos como `node` não entram).
    var runningApp: NSRunningApplication? {
        guard let bundlePath else { return nil }
        return NSWorkspace.shared.runningApplications.first {
            $0.bundleURL?.path == bundlePath && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
        }
    }
}
