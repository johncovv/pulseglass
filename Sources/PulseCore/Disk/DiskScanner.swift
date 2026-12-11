import Darwin
import Foundation

/// Uma pasta ou arquivo grande na árvore da análise. Só os filhos grandes ficam guardados;
/// o resto vira `otherSize`, para a árvore caber em poucos MB mesmo com milhões de arquivos.
public struct DiskNode: Sendable, Identifiable, Equatable {
    public var path: String
    public var name: String
    public var size: Int64
    public var isDirectory: Bool
    /// O macOS não deixou ler (pasta protegida): o tamanho fica de fora.
    public var unreadable: Bool
    public var children: [DiskNode]
    /// Arquivos soltos e subpastas pequenas, somados.
    public var otherSize: Int64
    public var id: String { path }

    public init(path: String, name: String, size: Int64, isDirectory: Bool, unreadable: Bool = false,
                children: [DiskNode] = [], otherSize: Int64 = 0) {
        self.path = path; self.name = name; self.size = size; self.isDirectory = isDirectory
        self.unreadable = unreadable; self.children = children; self.otherSize = otherSize
    }

    public func node(at path: String) -> DiskNode? {
        if path == self.path { return self }
        guard path.hasPrefix(self.path.hasSuffix("/") ? self.path : self.path + "/") else { return nil }
        for child in children { if let found = child.node(at: path) { return found } }
        return nil
    }

    /// A mesma árvore sem os caminhos removidos, com os tamanhos dos ancestrais já descontados.
    public func removing(_ paths: [String]) -> DiskNode {
        guard !paths.isEmpty else { return self }
        var copy = self
        var kept: [DiskNode] = []
        for child in children {
            if paths.contains(child.path) { copy.size -= child.size; continue }
            let prefix = child.path + "/"
            if paths.contains(where: { $0.hasPrefix(prefix) }) {
                let pruned = child.removing(paths)
                copy.size -= child.size - pruned.size
                kept.append(pruned)
            } else {
                kept.append(child)
            }
        }
        copy.children = kept.sorted { $0.size > $1.size }
        return copy
    }
}

public enum DiskScanner {
    public static let defaultMinKeep: Int64 = 50_000_000
    static let maxChildren = 80

    private struct Frame {
        var path: String
        var size: Int64 = 0
        var children: [DiskNode] = []
    }

    /// Hardlinks já contados, compartilhados entre varreduras paralelas (a store do pnpm é ligada aos projetos).
    final class LinkSet: @unchecked Sendable {
        private let lock = NSLock()
        private var seen = Set<UInt64>()
        func insert(_ key: UInt64) -> Bool { lock.lock(); defer { lock.unlock() }; return seen.insert(key).inserted }
    }

    /// Mede `root` com fts (sem seguir links, sem sair do volume). Hardlinks contam uma vez só.
    /// `progress` recebe os bytes contados desde a última chamada.
    /// Devolve `nil` se a Task for cancelada ou se `root` não puder ser lido.
    public static func scan(_ root: URL, skip: [String] = [], minKeep: Int64 = defaultMinKeep,
                            progress: (@Sendable (Int64) -> Void)? = nil) -> DiskNode? {
        scan(root, skip: Set(skip), minKeep: minKeep, links: LinkSet(), progress: progress)
    }

    static func scan(_ root: URL, skip: Set<String>, minKeep: Int64, links: LinkSet,
                     progress: (@Sendable (Int64) -> Void)?) -> DiskNode? {
        guard let rootPath = strdup(root.path) else { return nil }
        defer { free(rootPath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [rootPath, nil]
        guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return nil }
        defer { fts_close(fts) }

        var stack: [Frame] = []
        var result: DiskNode?
        var pending: Int64 = 0
        var visited = 0
        var cancelled = false

        func finish(_ node: DiskNode) {
            if stack.isEmpty { result = node; return }
            stack[stack.count - 1].size += node.size
            if node.size >= minKeep || (node.unreadable && stack.count == 1) {
                stack[stack.count - 1].children.append(node)
            }
        }

        func close(_ frame: Frame, unreadable: Bool = false) -> DiskNode {
            var children = frame.children.sorted { $0.size > $1.size }
            if children.count > maxChildren { children = Array(children.prefix(maxChildren)) }
            let kept = children.reduce(Int64(0)) { $0 + $1.size }
            return DiskNode(path: frame.path, name: (frame.path as NSString).lastPathComponent, size: frame.size,
                            isDirectory: true, unreadable: unreadable, children: children, otherSize: max(0, frame.size - kept))
        }

        while !cancelled {
            // Libera os objetos temporários a cada entrada: sem isso a memória cresce com o número de arquivos.
            let more: Bool = autoreleasepool {
                guard let entry = fts_read(fts) else { return false }
                visited += 1
                if visited % 4_096 == 0 {
                    if Task.isCancelled { cancelled = true; return false }
                    progress?(pending); pending = 0
                }
                switch Int32(entry.pointee.fts_info) {
                case FTS_D:
                    let path = String(cString: entry.pointee.fts_path)
                    if skip.contains(path) { fts_set(fts, entry, FTS_SKIP) } else { stack.append(Frame(path: path)) }
                case FTS_DP:
                    let path = String(cString: entry.pointee.fts_path)
                    if let top = stack.last, top.path == path { stack.removeLast(); finish(close(top)) }
                case FTS_DNR, FTS_ERR:
                    let path = String(cString: entry.pointee.fts_path)
                    if let top = stack.last, top.path == path { stack.removeLast(); finish(close(top, unreadable: true)) }
                case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                    guard let st = entry.pointee.fts_statp?.pointee else { break }
                    if st.st_nlink > 1 && st.st_mode & S_IFMT == S_IFREG {
                        let key = UInt64(UInt32(bitPattern: st.st_dev)) << 40 ^ st.st_ino
                        if !links.insert(key) { break }
                    }
                    let bytes = Int64(st.st_blocks) * 512
                    pending += bytes
                    if stack.isEmpty || bytes >= minKeep {
                        let path = String(cString: entry.pointee.fts_path)
                        let node = DiskNode(path: path, name: (path as NSString).lastPathComponent, size: bytes, isDirectory: false)
                        if stack.isEmpty { result = node } else {
                            stack[stack.count - 1].size += bytes
                            stack[stack.count - 1].children.append(node)
                        }
                    } else {
                        stack[stack.count - 1].size += bytes
                    }
                default:
                    break
                }
                return true
            }
            if !more { break }
        }
        if cancelled || Task.isCancelled { return nil }
        progress?(pending)
        return result
    }

    /// Como `scan`, mas mede as pastas de primeiro nível em paralelo (mais rápido em SSD).
    /// `onChild` recebe cada pasta de primeiro nível assim que termina (para mostrar o progresso).
    public static func scanParallel(_ root: URL, skip: [String] = [], minKeep: Int64 = defaultMinKeep, width: Int = 4,
                                    progress: (@Sendable (Int64) -> Void)? = nil,
                                    onChild: (@Sendable (DiskNode) -> Void)? = nil) async -> DiskNode? {
        let skipped = Set(skip)
        let links = LinkSet()
        guard let entries = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else {
            return scan(root, skip: skipped, minKeep: minKeep, links: links, progress: progress)
        }
        // Volumes montados dentro da pasta (OrbStack, sshfs, Google Drive antigo) ficam de fora, como o FTS_XDEV faria.
        var rootStat = stat()
        let rootDevice = lstat(root.path, &rootStat) == 0 ? rootStat.st_dev : nil
        let roots = entries.filter { url in
            guard !skipped.contains(url.path) else { return false }
            var st = stat()
            return rootDevice == nil || (lstat(url.path, &st) == 0 && st.st_dev == rootDevice)
        }
        var children: [DiskNode] = []
        await withTaskGroup(of: DiskNode?.self) { group in
            var next = 0
            func add() {
                guard next < roots.count else { return }
                let url = roots[next]; next += 1
                group.addTask { scan(url, skip: skipped, minKeep: minKeep, links: links, progress: progress) }
            }
            for _ in 0..<min(width, roots.count) { add() }
            for await node in group {
                if let node { children.append(node); onChild?(node) }
                add()
            }
        }
        if Task.isCancelled { return nil }
        let size = children.reduce(Int64(0)) { $0 + $1.size }
        var frame = Frame(path: root.path)
        frame.size = size
        frame.children = children.filter { $0.size >= minKeep || ($0.unreadable && $0.isDirectory) }
        var kept = frame.children.sorted { $0.size > $1.size }
        if kept.count > maxChildren { kept = Array(kept.prefix(maxChildren)) }
        return DiskNode(path: root.path, name: root.lastPathComponent, size: size, isDirectory: true, children: kept,
                        otherSize: max(0, size - kept.reduce(Int64(0)) { $0 + $1.size }))
    }

    /// Tamanho total de um arquivo ou pasta (hardlinks uma vez só).
    public static func size(of url: URL) -> Int64 {
        scan(url, minKeep: .max)?.size ?? 0
    }
}
