import Darwin
import Foundation
import IOKit

/// Detalhamento aberto pelo clique num card: quem mais usa cada recurso.
public enum ProcessDetail: String, Sendable, CaseIterable {
    case cpu, gpu, memory, disk
    public var metric: Metric { Metric(rawValue: rawValue)! }
    /// Precisa de duas amostras (taxa); memória sai na primeira.
    public var isDelta: Bool { self != .memory }
}

public struct AppIdentity: Sendable, Hashable {
    public var name: String
    public var bundlePath: String?
    public init(name: String, bundlePath: String?) { self.name = name; self.bundlePath = bundlePath }
}

/// Contadores acumulados de um processo numa amostra.
public struct ProcessCounters: Sendable, Equatable {
    public var pid: Int32
    public var start: UInt64          // início do processo: distingue um pid reaproveitado
    public var app: AppIdentity
    public var memory: UInt64         // footprint físico (o "Memória" do Monitor de Atividade)
    public var cpuNanos: UInt64
    public var diskRead: UInt64
    public var diskWritten: UInt64
    public var gpuNanos: UInt64
    public init(pid: Int32, start: UInt64, app: AppIdentity, memory: UInt64 = 0, cpuNanos: UInt64 = 0,
                diskRead: UInt64 = 0, diskWritten: UInt64 = 0, gpuNanos: UInt64 = 0) {
        self.pid = pid; self.start = start; self.app = app; self.memory = memory; self.cpuNanos = cpuNanos
        self.diskRead = diskRead; self.diskWritten = diskWritten; self.gpuNanos = gpuNanos
    }
}

/// Uso somado de um app (todos os processos dele).
public struct AppUsage: Sendable, Equatable, Identifiable {
    public var name: String
    public var bundlePath: String?
    public var processes: Int
    public var memory: UInt64
    public var cpu: Double            // fração da máquina inteira (soma de todos os núcleos = 1)
    public var gpu: Double            // fração do tempo da GPU
    public var diskRead: Double       // B/s
    public var diskWrite: Double      // B/s
    /// Pacote do app ou, para executável solto, o nome (dois "PulseGlass" de origens diferentes não se misturam).
    public var id: String { bundlePath ?? "exe:" + name }
    public init(name: String, bundlePath: String? = nil, processes: Int = 1, memory: UInt64 = 0, cpu: Double = 0,
                gpu: Double = 0, diskRead: Double = 0, diskWrite: Double = 0) {
        self.name = name; self.bundlePath = bundlePath; self.processes = processes; self.memory = memory
        self.cpu = cpu; self.gpu = gpu; self.diskRead = diskRead; self.diskWrite = diskWrite
    }
}

public enum ProcessNaming {
    /// Agrupa pelo `.app` mais externo do caminho (helpers do Chrome/Teams contam como o app); senão, o nome do executável.
    public static func app(forPath path: String) -> AppIdentity? {
        guard !path.isEmpty else { return nil }
        if let range = path.range(of: ".app/") {
            let bundle = String(path[..<range.lowerBound]) + ".app"
            return AppIdentity(name: String((bundle as NSString).lastPathComponent.dropLast(4)), bundlePath: bundle)
        }
        return AppIdentity(name: (path as NSString).lastPathComponent, bundlePath: nil)
    }
}

public enum ProcessMath {
    public static let memoryThreshold: UInt64 = 300 * 1_048_576
    public static let limit = 40

    /// Soma por app; taxas só para processos presentes nas duas amostras (mesmo pid e mesmo início).
    public static func usage(previous: [ProcessCounters], current: [ProcessCounters], seconds: Double, cores: Int) -> [AppUsage] {
        let before = Dictionary(previous.map { (Key(pid: $0.pid, start: $0.start), $0) }, uniquingKeysWith: { a, _ in a })
        let window = max(seconds, 1e-9) * 1e9
        var apps: [AppIdentity: AppUsage] = [:]
        for c in current {
            var app = apps[c.app] ?? AppUsage(name: c.app.name, bundlePath: c.app.bundlePath, processes: 0)
            app.processes += 1
            app.memory += c.memory
            if let p = before[Key(pid: c.pid, start: c.start)] {
                app.cpu += delta(p.cpuNanos, c.cpuNanos) / window / Double(max(cores, 1))
                app.gpu += delta(p.gpuNanos, c.gpuNanos) / window
                app.diskRead += delta(p.diskRead, c.diskRead) / seconds
                app.diskWrite += delta(p.diskWritten, c.diskWritten) / seconds
            }
            apps[c.app] = app
        }
        return Array(apps.values)
    }

    /// Os maiores consumidores do recurso, já filtrados e ordenados.
    public static func top(_ apps: [AppUsage], for detail: ProcessDetail) -> [AppUsage] {
        let value: (AppUsage) -> Double
        let minimum: Double
        switch detail {
        case .memory: value = { Double($0.memory) }; minimum = Double(memoryThreshold)
        case .cpu: value = \.cpu; minimum = 0.001   // 0,1% da máquina ≈ 1,5% de um núcleo num chip de 15
        case .gpu: value = \.gpu; minimum = 0.001
        case .disk: value = { $0.diskRead + $0.diskWrite }; minimum = 1_000
        }
        return Array(apps.filter { value($0) >= minimum }.sorted { value($0) > value($1) }.prefix(limit))
    }

    private struct Key: Hashable { var pid: Int32; var start: UInt64 }
    private static func delta(_ a: UInt64, _ b: UInt64) -> Double { b >= a ? Double(b - a) : 0 }
}

public enum GPUClients {
    /// "pid 585, logd" → (585, "logd").
    public static func parseCreator(_ s: String) -> (pid: Int32, name: String)? {
        guard s.hasPrefix("pid "), let comma = s.firstIndex(of: ","),
              let pid = Int32(s[s.index(s.startIndex, offsetBy: 4)..<comma]) else { return nil }
        return (pid, s[s.index(after: comma)...].trimmingCharacters(in: .whitespaces))
    }

    public static func gpuTime(_ usage: [[String: Any]]) -> UInt64 {
        usage.reduce(0) { $0 + (($1["accumulatedGPUTime"] as? NSNumber)?.uint64Value ?? 0) }
    }

    /// Tempo de GPU acumulado por pid, lido dos clientes do acelerador (inclui processos do sistema).
    public static func read() -> [(pid: Int32, name: String, nanos: UInt64)] {
        var totals: [Int32: (String, UInt64)] = [:]
        for accelerator in IORegistry.entries(matching: "IOAccelerator") {
            var children: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(accelerator, kIOServicePlane, &children) == KERN_SUCCESS else { continue }
            while case let child = IOIteratorNext(children), child != 0 {
                defer { IOObjectRelease(child) }
                guard let creator = property(child, "IOUserClientCreator") as? String,
                      let (pid, name) = parseCreator(creator),
                      let usage = property(child, "AppUsage") as? [[String: Any]] else { continue }
                totals[pid, default: (name, 0)].1 += gpuTime(usage)
            }
            IOObjectRelease(children)
            IOObjectRelease(accelerator)
        }
        return totals.map { ($0.key, $0.value.0, $0.value.1) }
    }

    private static func property(_ entry: io_object_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}

/// Lê os processos só quando um detalhamento está aberto. Processos de outros usuários (root) o macOS
/// não deixa ler sem privilégio; a GPU vem do IORegistry e inclui todos.
public struct ProcessCollector {
    private var previous: [ProcessCounters]?
    private var previousAt: ContinuousClock.Instant?
    private var previousDetail: ProcessDetail?
    private var names: [Int32: (start: UInt64, app: AppIdentity?)] = [:]
    private let cores = max(ProcessInfo.processInfo.activeProcessorCount, 1)
    private static let timebase: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom)
    }()

    public init() {}

    /// `nil` na 1ª amostra de um detalhamento com taxa.
    public mutating func sample(_ detail: ProcessDetail, at now: ContinuousClock.Instant) -> [AppUsage]? {
        if detail != previousDetail { previous = nil; previousDetail = detail }
        let current = detail == .gpu ? readGPU() : readProcesses()
        defer { previous = current; previousAt = now }
        guard detail.isDelta else {
            return ProcessMath.usage(previous: [], current: current, seconds: 1, cores: cores)
        }
        guard let previous, let previousAt else { return nil }
        let seconds = (now - previousAt).seconds
        guard seconds > 0 else { return nil }
        return ProcessMath.usage(previous: previous, current: current, seconds: seconds, cores: cores)
    }

    private mutating func readProcesses() -> [ProcessCounters] {
        var pids = [pid_t](repeating: 0, count: 8192)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        guard count > 0 else { return [] }
        var seen = Set<Int32>()
        var result: [ProcessCounters] = []
        for pid in pids.prefix(count) where pid > 0 {
            var info = rusage_info_v4()
            let ok = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            guard ok == 0, let app = identity(pid, start: info.ri_proc_start_abstime) else { continue }
            seen.insert(pid)
            result.append(ProcessCounters(
                pid: pid, start: info.ri_proc_start_abstime, app: app, memory: info.ri_phys_footprint,
                cpuNanos: UInt64(Double(info.ri_user_time &+ info.ri_system_time) * Self.timebase),
                diskRead: info.ri_diskio_bytesread, diskWritten: info.ri_diskio_byteswritten))
        }
        names = names.filter { seen.contains($0.key) }
        return result
    }

    private mutating func readGPU() -> [ProcessCounters] {
        GPUClients.read().map { client in
            let app = identity(client.pid, start: 0) ?? AppIdentity(name: client.name, bundlePath: nil)
            return ProcessCounters(pid: client.pid, start: 0, app: app, gpuNanos: client.nanos)
        }
    }

    /// Caminho → app, guardado por pid para não refazer a cada amostra.
    private mutating func identity(_ pid: Int32, start: UInt64) -> AppIdentity? {
        if let cached = names[pid], cached.start == start { return cached.app }
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &path, UInt32(path.count))
        let app = length > 0 ? ProcessNaming.app(forPath: String(cString: path)) : nil
        names[pid] = (start, app)
        return app
    }
}

/// Isola a coleta fora da main thread.
public actor ProcessSampler {
    private var collector = ProcessCollector()
    public init() {}
    public func sample(_ detail: ProcessDetail) -> [AppUsage]? {
        collector.sample(detail, at: .now).map { ProcessMath.top($0, for: detail) }
    }
}
