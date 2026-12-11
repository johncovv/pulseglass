import AppKit
import Observation
import PulseCore

/// Telas do menu além do painel geral.
enum PanelRoute: Equatable {
    case process(ProcessDetail), network, trash, caches
    var processDetail: ProcessDetail? { if case .process(let d) = self { d } else { nil } }
}

/// Navegação do menu: abrir uma tela liga a coleta dela; voltar ou fechar o menu desliga.
@MainActor @Observable
final class PanelRouter {
    private(set) var route: PanelRoute?
    @ObservationIgnored let processes = ProcessMonitor()
    @ObservationIgnored let network = NetworkTester()
    @ObservationIgnored let trash = TrashTool()
    @ObservationIgnored let caches = CacheCleaner()

    func go(_ route: PanelRoute?) {
        guard route != self.route else { return }
        self.route = route
        processes.show(route?.processDetail)
        if route == .trash { trash.refresh() }
        if route == .caches { caches.scan() } else { caches.stopScan() }
    }
}

/// Teste de rede: pesado só durante os ~15 s do teste; o resultado fica guardado até a próxima vez.
@MainActor @Observable
final class NetworkTester {
    enum State: Equatable { case idle, running, done(NetworkQualityResult), failed }
    private(set) var state: State = .idle
    private(set) var startedAt: Date?

    func start() {
        guard state != .running else { return }
        state = .running
        startedAt = .now
        Task { [weak self] in
            let result = await NetworkQuality.run()
            self?.state = result.map { .done($0) } ?? .failed
        }
    }
}

@MainActor @Observable
final class TrashTool {
    private(set) var items: Int?
    private(set) var bytes: Int64?
    private(set) var isEmptying = false
    private(set) var failed = false

    func refresh() {
        items = nil; bytes = nil; failed = false
        Task { [weak self] in
            let (count, size) = await Task.detached(priority: .utility) {
                (Trash.itemCount(), DiskUsage.allocatedSize(of: Trash.url))
            }.value
            self?.items = count; self?.bytes = size
        }
    }

    func empty() {
        isEmptying = true
        Task { [weak self] in
            let ok = await Task.detached(priority: .userInitiated) { Trash.empty() }.value
            self?.isEmptying = false
            self?.failed = !ok
            if ok { self?.refresh() }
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
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    private let home = FileManager.default.homeDirectoryForCurrentUser

    var selectedBytes: Int64 { rows.filter(\.selected).compactMap(\.bytes).reduce(0, +) }
    var totalBytes: Int64 { rows.compactMap(\.bytes).reduce(0, +) }
    var isScanning: Bool { rows.contains { $0.bytes == nil } }
    func rows(in section: CacheTarget.Section) -> [Row] { rows.filter { $0.cache.section == section } }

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
        let total = chosen.compactMap(\.bytes).reduce(0, +)
        let home = self.home
        isCleaning = true
        Task { [weak self] in
            await Task.detached(priority: .userInitiated) { chosen.forEach { $0.cache.clean(home: home) } }.value
            self?.isCleaning = false
            self?.scan()
            self?.freed = total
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
