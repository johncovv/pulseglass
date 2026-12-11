import Testing
import Foundation
@testable import PulseCore

private func tempTree() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("pg-disk-\(UUID().uuidString)")
    let fm = FileManager.default
    try fm.createDirectory(at: root.appendingPathComponent("big/inner"), withIntermediateDirectories: true)
    try fm.createDirectory(at: root.appendingPathComponent("small"), withIntermediateDirectories: true)
    try fm.createDirectory(at: root.appendingPathComponent("skipme"), withIntermediateDirectories: true)
    try Data(count: 3_000_000).write(to: root.appendingPathComponent("big/inner/a.bin"))
    try Data(count: 1_000_000).write(to: root.appendingPathComponent("big/b.bin"))
    try Data(count: 10_000).write(to: root.appendingPathComponent("small/c.bin"))
    try Data(count: 2_000_000).write(to: root.appendingPathComponent("skipme/d.bin"))
    return root
}

struct CacheCatalogTests {
    @Test func everyCacheStaysInsideHomeAndIsNotAWholeCachesFolder() {
        let home = URL(fileURLWithPath: "/Users/teste")
        for target in CacheTarget.catalog {
            for url in target.folders(home: home) {
                #expect(url.path.hasPrefix("/Users/teste/"))
                #expect(url.path != "/Users/teste/Library/Caches")
                #expect(!url.path.contains("/Library/Containers/"))   // pasta de outro app sandbox: o macOS pediria permissão
            }
        }
        #expect(Set(CacheTarget.catalog.map(\.id)).count == CacheTarget.catalog.count)
    }
    @Test func appCachesKnowWhichAppMustBeClosed() {
        let apps = CacheTarget.catalog.filter { $0.section == .apps }
        #expect(!apps.isEmpty)
        #expect(apps.allSatisfy { $0.bundleID != nil })
        #expect(CacheTarget.catalog.contains { $0.section == .development })
    }
}

struct BubbleLayoutTests {
    @Test func bubblesDoNotOverlapAndFitTheBox() {
        let values: [Double] = [182, 104, 20, 19, 16, 15, 12, 11, 10, 6, 5, 0.5]
        let size = CGSize(width: 660, height: 520)
        let rects = BubbleLayout.pack(values, in: size)
        #expect(rects.count == values.count)
        for r in rects {
            #expect(r.minX >= -0.5 && r.minY >= -0.5 && r.maxX <= size.width + 0.5 && r.maxY <= size.height + 0.5)
        }
        for i in rects.indices { for j in rects.indices where j > i {
            let a = rects[i], b = rects[j]
            let d = hypot(a.midX - b.midX, a.midY - b.midY)
            #expect(d >= a.width / 2 + b.width / 2 - 0.5)
        } }
    }
    @Test func biggerValueGetsBiggerBubble() {
        let rects = BubbleLayout.pack([100, 25], in: CGSize(width: 400, height: 300))
        #expect(rects[0].width > rects[1].width)
    }
    @Test func emptyAndZeroValues() {
        #expect(BubbleLayout.pack([], in: CGSize(width: 100, height: 100)).isEmpty)
        #expect(BubbleLayout.pack([0, 0], in: CGSize(width: 100, height: 100)).count == 2)
    }
}

struct DiskScannerTests {
    @Test func sizesFoldersAndKeepsOnlyBigChildren() throws {
        let root = try tempTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let tree = try #require(DiskScanner.scan(root, skip: [root.appendingPathComponent("skipme").path], minKeep: 500_000))
        #expect(tree.size >= 4_000_000)
        #expect(tree.size < 5_500_000)                 // skipme (2 MB) não entra
        let big = try #require(tree.children.first)
        #expect(big.name == "big")
        #expect(big.children.contains { $0.name == "inner" })
        #expect(!tree.children.contains { $0.name == "small" })   // pequeno demais: vai para otherSize
        #expect(tree.otherSize > 0)
        #expect(tree.children.map(\.size) == tree.children.map(\.size).sorted(by: >))
    }
    @Test func hardlinksCountOnce() throws {
        let root = try tempTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let before = try #require(DiskScanner.scan(root, skip: [], minKeep: 1)).size
        try FileManager.default.linkItem(at: root.appendingPathComponent("big/b.bin"), to: root.appendingPathComponent("small/link.bin"))
        let after = try #require(DiskScanner.scan(root, skip: [], minKeep: 1)).size
        #expect(after == before)
    }
    @Test func parallelScanMatchesSerialScan() async throws {
        let root = try tempTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let serial = try #require(DiskScanner.scan(root, minKeep: 500_000))
        let finished = Counter()
        let parallel = try #require(await DiskScanner.scanParallel(root, minKeep: 500_000, onChild: { _ in finished.add() }))
        #expect(finished.value == 3)                // big, small, skipme: cada pasta de primeiro nível avisa ao terminar
        #expect(parallel.size == serial.size)
        #expect(parallel.children.map(\.name) == serial.children.map(\.name))
    }
    @Test func removingANodeUpdatesAncestors() throws {
        let root = try tempTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let tree = try #require(DiskScanner.scan(root, skip: [], minKeep: 500_000))
        let inner = root.appendingPathComponent("big/inner").path
        let innerSize = try #require(tree.children.first { $0.name == "big" }?.children.first { $0.name == "inner" }?.size)
        let pruned = tree.removing([inner])
        #expect(pruned.size == tree.size - innerSize)
        #expect(pruned.children.first { $0.name == "big" }?.children.contains { $0.name == "inner" } == false)
    }
}

struct RemovalPolicyTests {
    let home = "/Users/teste"
    @Test func standardFoldersAndHomeAreProtected() {
        for p in ["/Users/teste", "/Users/teste/Documents", "/Users/teste/Downloads", "/Users/teste/Desktop",
                  "/Users/teste/Library", "/Users/teste/Pictures", "/Users/teste/Movies", "/Users/teste/Music"] {
            #expect(!RemovalPolicy.canRemove(p, home: home), "\(p)")
        }
    }
    @Test func contentsOfUserFoldersAreRemovable() {
        #expect(RemovalPolicy.canRemove("/Users/teste/Documents/Projeto antigo", home: home))
        #expect(RemovalPolicy.canRemove("/Users/teste/Downloads/instalador.dmg", home: home))
        #expect(RemovalPolicy.canRemove("/Users/teste/.npm", home: home))
    }
    @Test func libraryPhotosAndSystemAreReadOnly() {
        #expect(!RemovalPolicy.canRemove("/Users/teste/Library/Containers/com.x", home: home))
        #expect(!RemovalPolicy.canRemove("/Users/teste/Pictures/Photos Library.photoslibrary", home: home))
        #expect(!RemovalPolicy.canRemove("/Users/teste/Pictures/Photos Library.photoslibrary/originals", home: home))
        #expect(!RemovalPolicy.canRemove("/System/Library", home: home))
        #expect(!RemovalPolicy.canRemove("/Users/teste/Music/Music", home: home))
        #expect(!RemovalPolicy.canRemove("/Users/teste/Movies/iMovie Library.imovielibrary", home: home))
        #expect(!RemovalPolicy.canRemove("/Users/teste/Movies/Projeto.fcpbundle/x", home: home))
        #expect(!RemovalPolicy.canRemove("/Users/teste/Pictures/Lightroom/Catalogo.lrcat", home: home))
        #expect(!RemovalPolicy.canRemove("/Users/outro/Documents/x", home: home))
    }
    @Test func appsAreRemovableOnlyAsWholeBundles() {
        #expect(RemovalPolicy.canRemove("/Applications/Jogo.app", home: home))
        #expect(!RemovalPolicy.canRemove("/Applications/Jogo.app/Contents", home: home))
        #expect(!RemovalPolicy.canRemove("/Applications/Utilities", home: home))
    }
    @Test func recommendationRootsAllowTheirDirectChildren() {
        let backup = "/Users/teste/Library/Application Support/MobileSync/Backup/0000-ABC"
        #expect(RemovalPolicy.canRemove(backup, home: home))
        #expect(!RemovalPolicy.canRemove("/Users/teste/Library/Application Support/MobileSync/Backup", home: home))
        #expect(RemovalPolicy.canRemove("/Users/teste/Library/Caches/com.spotify.client", home: home))
    }
}

struct RecommendationTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    @Test func oldOrInstallerDownloadsAreCandidates() {
        let old = now.addingTimeInterval(-100 * 86_400), recent = now.addingTimeInterval(-5 * 86_400)
        #expect(OldDownloads.isCandidate(name: "foto.jpg", lastUse: old, now: now))
        #expect(!OldDownloads.isCandidate(name: "foto.jpg", lastUse: recent, now: now))
        #expect(!OldDownloads.isCandidate(name: "App.dmg", lastUse: now.addingTimeInterval(-86_400), now: now))   // baixado ontem: ainda pode ser usado
        #expect(OldDownloads.isCandidate(name: "App.dmg", lastUse: recent.addingTimeInterval(-3 * 86_400), now: now))
        #expect(OldDownloads.isCandidate(name: "Instalador.PKG", lastUse: old, now: now))
        #expect(!OldDownloads.isCandidate(name: ".DS_Store", lastUse: old, now: now))
    }
    @Test func appsUnusedForThreeMonths() {
        #expect(UnusedApps.isUnused(lastUsed: now.addingTimeInterval(-120 * 86_400), now: now))
        #expect(!UnusedApps.isUnused(lastUsed: now.addingTimeInterval(-10 * 86_400), now: now))
        #expect(UnusedApps.isUnused(lastUsed: nil, now: now))       // nunca aberto
    }
    @Test func readsIPhoneBackupInfo() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let info = try #require(IPhoneBackups.info(from: ["Device Name": "iPhone da Ana", "Last Backup Date": date, "Target Identifier": "UDID-1"]))
        #expect(info.device == "iPhone da Ana")
        #expect(info.identifier == "UDID-1")
        #expect(info.date == date)
        #expect(IPhoneBackups.info(from: [:]) == nil)
    }
    @Test func newestBackupIsPerDeviceIdentifierNotName() {
        let old = Date(timeIntervalSince1970: 1_000), new = Date(timeIntervalSince1970: 2_000)
        let a = URL(fileURLWithPath: "/b/a"), b = URL(fileURLWithPath: "/b/b"), c = URL(fileURLWithPath: "/b/c")
        let items = [
            IPhoneBackups.Item(url: a, info: .init(device: "iPhone", identifier: "1", date: old), size: 1, isNewest: false),
            IPhoneBackups.Item(url: b, info: .init(device: "iPhone", identifier: "1", date: new), size: 1, isNewest: false),
            IPhoneBackups.Item(url: c, info: .init(device: "iPhone", identifier: "2", date: old), size: 1, isNewest: false),
        ]
        let marked = IPhoneBackups.markNewest(items)
        #expect(marked.filter(\.isNewest).map(\.url) == [b, c])
    }
}

struct RemoverTests {
    @Test func deleteRemovesAndReportsFailures() throws {
        let root = try tempTree()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("small")
        let missing = root.appendingPathComponent("nao-existe")
        let failures = Remover.delete([target, missing])
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(failures.map(\.path) == [missing.path])
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func add() { lock.lock(); count += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return count }
}
