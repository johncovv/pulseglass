import AppKit
import Observation
import SwiftUI
import PulseCore

/// Um item que pode ir para a revisão de remoção.
struct RemovalItem: Identifiable, Hashable {
    enum Group: Int, CaseIterable, Comparable {
        case marked, downloads, apps, backups, caches
        static func < (a: Group, b: Group) -> Bool { a.rawValue < b.rawValue }
        var title: String {
            switch self {
            case .marked: "Pastas marcadas no mapa"
            case .downloads: "Downloads antigos"
            case .apps: "Apps sem uso"
            case .backups: "Backups do iPhone"
            case .caches: "Caches"
            }
        }
        var hint: String {
            switch self {
            case .marked: "Escolhidas por você em Explorar"
            case .downloads: "Arquivos sem uso há meses e instaladores que sobraram"
            case .apps: "Apps grandes que você não abre há mais de 3 meses"
            case .backups: "Cópias locais; o backup mais novo de cada aparelho vem desmarcado"
            case .caches: "Arquivos temporários que os apps e ferramentas recriam"
            }
        }
        var color: Color {
            switch self {
            case .marked: .orange
            case .downloads: .cyan
            case .apps: .indigo
            case .backups: .gray
            case .caches: .orange
            }
        }
        /// Arquivos que só existem no Mac da pessoa: pedem cuidado extra ao apagar de vez.
        var isPersonal: Bool { self == .marked || self == .downloads || self == .backups }
    }

    var url: URL
    var name: String
    var detail: String
    var size: Int64
    var group: Group
    var preselected = true
    /// App que precisa estar fechado (caches); conferido de novo na hora de remover.
    var bundleID: String? = nil
    var id: String { url.path }
}

struct DiskCategory: Identifiable {
    var name: String
    var color: Color
    var bytes: Int64
    var id: String { name }
}

struct Recommendation: Identifiable {
    var group: RemovalItem.Group
    var title: String
    var symbol: String
    var summary: String
    var items: [RemovalItem]
    var bytes: Int64 { items.filter(\.preselected).reduce(0) { $0 + $1.size } }
    var id: RemovalItem.Group { group }
}

/// Estado da janela Espaço em Disco. Nada roda até "Analisar"; ao fechar a janela, tudo é descartado.
@MainActor @Observable
final class DiskSpaceModel {
    enum Phase: Equatable { case idle, scanning, ready }
    enum Section: Hashable { case home, processes, overview, explore, network, trash, caches, settings
        var isTool: Bool { self == .network || self == .trash || self == .caches }
    }
    enum Mode: Hashable { case navigate, select }
    enum How: Hashable { case trash, delete }

    struct Volume { var name: String; var total: Int64; var available: Int64; var used: Int64 { max(0, total - available) } }

    struct Review: Identifiable {
        var items: [RemovalItem]
        var excluded: Set<String>
        var how: How = .trash
        var collapsed: Set<RemovalItem.Group> = []
        let id = UUID()
        var chosen: [RemovalItem] { items.filter { !excluded.contains($0.id) } }
        var total: Int64 { chosen.reduce(0) { $0 + $1.size } }
        var groups: [RemovalItem.Group] { Array(Set(items.map(\.group))).sorted() }
        func items(in group: RemovalItem.Group) -> [RemovalItem] { items.filter { $0.group == group } }
        var personalCount: Int { chosen.filter(\.group.isPersonal).count }
    }

    struct Outcome: Equatable {
        var bytes: Int64
        var count: Int
        var failed: Int = 0
        /// Apps (ou donos de cache) abertos na hora de remover: ficaram de fora.
        var skippedOpen: Int = 0
        /// Apagados só em parte (arquivos bloqueados dentro da pasta).
        var partial: Int = 0
        var how: How
        var emptiedTrash = false
    }

    private(set) var phase: Phase = .idle
    var section: Section = .overview
    private(set) var volume: Volume
    private(set) var scannedBytes: Int64 = 0
    private(set) var partial: [DiskNode] = []
    private(set) var scanStep = "Medindo pastas…"
    /// Busca de recomendações: etapas concluídas de 5 (progresso real, por etapa).
    private(set) var recommendationProgress: Double = 0
    /// Remoção em andamento: itens já processados de quantos.
    private(set) var removedCount = 0
    private(set) var removalTotal = 0
    private(set) var home: DiskNode?
    private(set) var applications: DiskNode?
    private(set) var scannedAt: Date?
    private(set) var scanSeconds: Double = 0
    private(set) var categories: [DiskCategory] = []
    private(set) var recommendations: [Recommendation] = []
    private(set) var trashItems = 0
    private(set) var trashBytes: Int64 = 0
    /// Movido para o Lixo nesta sessão: continua ocupando o disco, então não pode virar "Sistema".
    private var movedToTrash: Int64 = 0

    // Explorar
    private(set) var path: [String] = []
    var mode: Mode = .select
    private(set) var selection: [RemovalItem] = []

    // Remoção
    var review: Review?
    var confirmingDelete = false
    private(set) var isRemoving = false
    var outcome: Outcome?

    @ObservationIgnored private var task: Task<Void, Never>?
    let homeURL = FileManager.default.homeDirectoryForCurrentUser

    init() { volume = Self.readVolume() }

    deinit { task?.cancel() }

    static func readVolume() -> Volume {
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeLocalizedNameKey])
        return Volume(name: values?.volumeLocalizedName ?? "Macintosh HD", total: Int64(values?.volumeTotalCapacity ?? 0),
                      available: values?.volumeAvailableCapacityForImportantUsage ?? 0)
    }

    // MARK: Análise

    func start() {
        guard phase != .scanning else { return }
        task?.cancel()
        phase = .scanning
        scannedBytes = 0
        partial = []
        scanStep = "Medindo pastas…"
        volume = Self.readVolume()
        let home = homeURL
        let skip = ["Library/Containers", "Library/Group Containers", "Library/Mobile Documents"].map { home.appendingPathComponent($0).path }
        let began = Date()
        task = Task { [weak self] in
            let progress: @Sendable (Int64) -> Void = { bytes in Task { @MainActor in self?.scannedBytes += bytes } }
            let child: @Sendable (DiskNode) -> Void = { node in Task { @MainActor in self?.addPartial(node) } }
            async let apps = DiskScanner.scanParallel(URL(fileURLWithPath: "/Applications"), progress: progress)
            let tree = await DiskScanner.scanParallel(home, skip: skip, progress: progress, onChild: child)
            let appsTree = await apps
            guard !Task.isCancelled, let self, let tree else { return }
            self.scanStep = "Procurando o que dá para liberar…"
            let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
            self.recommendationProgress = 0
            let step: @Sendable (Double) -> Void = { [weak self] value in Task { @MainActor in self?.recommendationProgress = value } }
            let search = Task.detached(priority: .userInitiated) {
                Self.findRecommendations(home: home, applications: appsTree, running: running, progress: step)
            }
            let recs = await withTaskCancellationHandler { await search.value } onCancel: { search.cancel() }
            guard !Task.isCancelled else { return }
            self.home = tree
            self.applications = appsTree
            self.recommendations = recs.recommendations
            self.trashItems = recs.trashItems
            self.trashBytes = recs.trashBytes
            self.scanSeconds = Date().timeIntervalSince(began)
            self.scannedAt = .now
            self.path = [tree.path]
            self.selection = []
            self.movedToTrash = 0
            self.recomputeCategories()
            self.phase = .ready
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        phase = home == nil ? .idle : .ready
    }

    private func addPartial(_ node: DiskNode) {
        guard node.size > 0 else { return }
        partial.append(node)
        partial.sort { $0.size > $1.size }
        if partial.count > 12 { partial.removeLast(partial.count - 12) }
    }

    private func recomputeCategories() {
        guard let home else { categories = []; return }
        func size(_ names: [String]) -> Int64 {
            names.reduce(0) { sum, name in sum + (home.children.first { $0.name == name }?.size ?? 0) }
        }
        let media = size(["Pictures", "Movies", "Music"])
        let documents = size(["Documents", "Desktop"])
        let downloads = size(["Downloads"])
        let library = size(["Library"])
        let apps = applications?.size ?? 0
        let other = max(0, home.size - media - documents - downloads - library)
        let system = max(0, volume.used - home.size - apps - movedToTrash)
        categories = [
            DiskCategory(name: "Fotos e vídeos", color: .pink, bytes: media),
            DiskCategory(name: "Dados de apps", color: .purple, bytes: library),
            DiskCategory(name: "Aplicativos", color: .blue, bytes: apps),
            DiskCategory(name: "Documentos", color: .orange, bytes: documents),
            DiskCategory(name: "Downloads", color: .cyan, bytes: downloads),
            DiskCategory(name: "Outros", color: .indigo, bytes: other),
            DiskCategory(name: "Sistema", color: .gray, bytes: system),
        ].filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
    }

    struct Found: Sendable {
        var recommendations: [Recommendation]
        var trashItems: Int
        var trashBytes: Int64
    }

    nonisolated static func findRecommendations(home: URL, applications: DiskNode?, running: Set<String>,
                                                progress: @Sendable (Double) -> Void = { _ in }) -> Found {
        let now = Date()
        var recs: [Recommendation] = []
        let dateFormat = Date.FormatStyle(date: .abbreviated, time: .omitted)

        let downloads = OldDownloads.find(in: home.appendingPathComponent("Downloads"), now: now).map { item in
            RemovalItem(url: item.url, name: item.url.lastPathComponent,
                        detail: item.isInstaller ? "Instalador" : "Sem uso desde \(item.lastUse.map { $0.formatted(dateFormat) } ?? "—")",
                        size: item.size, group: .downloads)
        }
        progress(0.2)
        if !downloads.isEmpty {
            recs.append(Recommendation(group: .downloads, title: "Downloads antigos", symbol: "arrow.down.circle",
                                       summary: "Instaladores e arquivos que você não abre há mais de 3 meses.", items: downloads))
        }

        progress(0.4)
        if let applications {
            let apps = UnusedApps.find(in: applications, running: running, now: now).map { item in
                // Sem data de uso (Spotlight desligado, app usado só por linha de comando): aparece, mas desmarcado.
                RemovalItem(url: item.url, name: item.url.deletingPathExtension().lastPathComponent,
                            detail: item.lastUsed.map { "Aberto pela última vez em \($0.formatted(dateFormat))" } ?? "Sem registro de uso",
                            size: item.size, group: .apps, preselected: item.lastUsed != nil)
            }
            if !apps.isEmpty {
                recs.append(Recommendation(group: .apps, title: "Apps sem uso", symbol: "square.grid.2x2",
                                           summary: "\(apps.count) \(apps.count == 1 ? "app grande" : "apps grandes") que você não abre há mais de 3 meses.",
                                           items: apps))
            }
        }

        progress(0.55)
        let backups = IPhoneBackups.find(home: home).map { item in
            RemovalItem(url: item.url, name: item.info.device,
                        detail: (item.info.date.map { "Backup de \($0.formatted(dateFormat))" } ?? "Backup local") + (item.isNewest ? " · o mais novo" : ""),
                        size: item.size, group: .backups, preselected: !item.isNewest)
        }
        if !backups.isEmpty {
            recs.append(Recommendation(group: .backups, title: "Backups do iPhone", symbol: "iphone",
                                       summary: "Cópias locais de iPhone e iPad. Se o aparelho faz backup no iCloud, as antigas não fazem falta.",
                                       items: backups))
        }

        progress(0.7)
        let caches: [RemovalItem] = CacheTarget.catalog.flatMap { target -> [RemovalItem] in
            if let id = target.bundleID, !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty { return [] }
            return target.folders(home: home).compactMap { url in
                // Só o que apagar libera de fato (a store do pnpm divide arquivos com os projetos por hardlink).
                let size = DiskUsage.allocatedSize(of: url)
                guard size >= 50_000_000 else { return nil }
                return RemovalItem(url: url, name: target.name, detail: target.detail, size: size, group: .caches, bundleID: target.bundleID)
            }
        }
        if !caches.isEmpty {
            recs.append(Recommendation(group: .caches, title: "Caches", symbol: "sparkles",
                                       summary: "Arquivos temporários que os apps e ferramentas recriam quando precisam.", items: caches))
        }

        progress(0.9)
        let found = Found(recommendations: recs.sorted { $0.bytes > $1.bytes }, trashItems: Trash.itemCount() ?? 0,
                          trashBytes: DiskScanner.size(of: Trash.url))
        progress(1)
        return found
    }

    var reclaimable: Int64 { recommendations.reduce(0) { $0 + $1.bytes } + trashBytes }

    /// Progresso da análise: 90% pela medição das pastas, 10% pelas etapas das recomendações.
    var scanProgress: Double {
        if scanStep.hasPrefix("Procurando") { return 0.9 + 0.1 * recommendationProgress }
        return min(Double(scannedBytes) / Double(max(volume.used, 1)), 0.99) * 0.9
    }

    // MARK: Explorar

    var currentNode: DiskNode? { path.last.flatMap { home?.node(at: $0) } }

    func open(_ node: DiskNode) {
        guard node.isDirectory, !node.children.isEmpty else { return }
        path.append(node.path)
    }

    func goTo(depth: Int) { if depth < path.count { path.removeLast(path.count - depth - 1) } }

    /// Nomes das pastas padrão em português (como o Finder mostra), independente do idioma do app.
    static let standardNames = ["Desktop": "Mesa", "Documents": "Documentos", "Downloads": "Downloads", "Pictures": "Imagens",
                                "Movies": "Filmes", "Music": "Música", "Public": "Público", "Library": "Biblioteca",
                                "Applications": "Aplicativos", ".Trash": "Lixo"]

    func displayName(_ node: DiskNode) -> String {
        if node.path == homeURL.path { return "Pasta pessoal" }
        if (node.path as NSString).deletingLastPathComponent == homeURL.path, let name = Self.standardNames[node.name] { return name }
        return node.name
    }

    func canSelect(_ node: DiskNode) -> Bool { !node.unreadable && RemovalPolicy.canRemove(node.path, home: homeURL.path) }

    func isSelected(_ node: DiskNode) -> Bool { selection.contains { $0.id == node.path } }

    func toggle(_ node: DiskNode) {
        if let i = selection.firstIndex(where: { $0.id == node.path }) { selection.remove(at: i); return }
        guard canSelect(node) else { return }
        // Marcar uma pasta já cobre o que estava marcado dentro dela.
        selection.removeAll { $0.id.hasPrefix(node.path + "/") }
        if selection.contains(where: { node.path.hasPrefix($0.id + "/") }) { return }
        let parent = (node.path as NSString).deletingLastPathComponent
        let shownParent = parent.hasPrefix(homeURL.path) ? "~" + parent.dropFirst(homeURL.path.count) : parent
        selection.append(RemovalItem(url: URL(fileURLWithPath: node.path), name: displayName(node), detail: shownParent + "/",
                                     size: node.size, group: .marked))
    }

    func deselect(_ item: RemovalItem) { selection.removeAll { $0.id == item.id } }
    func clearSelection() { selection = [] }
    var selectionBytes: Int64 { selection.reduce(0) { $0 + $1.size } }

    /// Cor da bolha: a da categoria da pasta de primeiro nível.
    func color(for node: DiskNode) -> Color {
        let rel = node.path.hasPrefix(homeURL.path + "/") ? String(node.path.dropFirst(homeURL.path.count + 1)) : node.name
        let top = rel.split(separator: "/").first.map(String.init) ?? rel
        switch top {
        case "Pictures", "Movies", "Music": return .pink
        case "Documents", "Desktop": return .orange
        case "Downloads": return .cyan
        case "Library": return .purple
        default: return top.hasPrefix(".") ? .orange : .indigo
        }
    }

    // MARK: Revisão e remoção

    func reviewAll() { openReview(recommendations.flatMap(\.items)) }
    func review(_ group: RemovalItem.Group) { openReview(recommendations.first { $0.group == group }?.items ?? []) }
    func reviewSelection() { openReview(selection) }

    private func openReview(_ items: [RemovalItem]) {
        guard !items.isEmpty else { return }
        let sorted = items.sorted { ($0.group, -$0.size) < ($1.group, -$1.size) }
        review = Review(items: sorted, excluded: Set(sorted.filter { !$0.preselected }.map(\.id)))
    }

    func perform() {
        guard !isRemoving, let review, !review.chosen.isEmpty else { return }
        let home = homeURL
        // Confere de novo na hora: regra de remoção, mesmo volume e apps abertos agora (não na hora da análise).
        let running = NSWorkspace.shared.runningApplications
        let openPaths = Set(running.compactMap { $0.bundleURL?.path })
        let openIDs = Set(running.compactMap(\.bundleIdentifier))
        let allowed = review.chosen.filter { item in
            RemovalPolicy.canRemove(item.url.path, home: home.path)
                && (!item.url.path.hasPrefix(home.path + "/") || Remover.sameVolume(item.url, as: home))
        }
        let isOpen: (RemovalItem) -> Bool = { item in
            openPaths.contains(item.url.path) || item.bundleID.map(openIDs.contains) == true
        }
        let items = allowed.filter { !isOpen($0) }
        let skippedOpen = allowed.count - items.count
        let refused = review.chosen.count - allowed.count
        let how = review.how
        isRemoving = true
        confirmingDelete = false
        removedCount = 0
        removalTotal = items.count
        Task { [weak self] in
            let tick: @Sendable (Int) -> Void = { done in Task { @MainActor in self?.removedCount = done } }
            let failed = await Task.detached(priority: .userInitiated) {
                how == .trash ? Remover.trash(items.map(\.url), progress: tick) : Remover.delete(items.map(\.url), progress: tick)
            }.value
            guard let self else { return }
            let failedPaths = Set(failed.map(\.path))
            let done = items.filter { !failedPaths.contains($0.url.path) }
            let partial = failed.filter { FileManager.default.fileExists(atPath: $0.path) && how == .delete }.count
            let paths = done.map(\.url.path)
            self.home = self.home?.removing(paths)
            self.applications = self.applications?.removing(paths)
            self.recommendations = self.recommendations.compactMap { rec in
                var rec = rec
                rec.items.removeAll { paths.contains($0.id) }
                return rec.items.isEmpty ? nil : rec
            }
            self.selection.removeAll { paths.contains($0.id) }
            if let current = self.path.last, paths.contains(where: { current == $0 || current.hasPrefix($0 + "/") }) {
                self.path = [self.home?.path ?? self.homeURL.path]
            }
            let bytes = done.reduce(0) { $0 + $1.size }
            if how == .trash { self.movedToTrash += bytes }
            self.volume = Self.readVolume()
            self.recomputeCategories()
            self.isRemoving = false
            self.confirmingDelete = false
            self.review = nil
            self.outcome = Outcome(bytes: bytes, count: done.count, failed: items.count - done.count - partial + refused,
                                   skippedOpen: skippedOpen, partial: partial, how: how)
            if how == .trash { self.refreshTrash() }
        }
    }

    func refreshTrash() {
        Task { [weak self] in
            let (count, size) = await Task.detached(priority: .utility) { (Trash.itemCount() ?? 0, DiskScanner.size(of: Trash.url)) }.value
            self?.trashItems = count
            self?.trashBytes = size
        }
    }
}
