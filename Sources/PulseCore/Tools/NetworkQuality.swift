import Foundation

public struct NetworkQualityResult: Sendable, Equatable {
    public var downloadBitsPerSecond: Double
    public var uploadBitsPerSecond: Double
    /// Latência com a rede parada (base RTT).
    public var idleLatencyMs: Double?
    /// Latência com a rede carregada (60000 / RPM): o que pesa em chamadas de vídeo e jogos.
    public var loadedLatencyMs: Double?
    public var interface: String?
    /// A nota de responsividade que o próprio networkQuality dá (o pior dos dois sentidos).
    public var rating: Rating? = nil

    public enum Rating: Int, Sendable, Comparable {
        case low, medium, high
        public static func < (a: Rating, b: Rating) -> Bool { a.rawValue < b.rawValue }
        public var title: String { switch self { case .low: "Baixa"; case .medium: "Média"; case .high: "Alta" } }
    }
}

/// Teste de rede com o `networkQuality` que vem no macOS (servidores da Apple, ~15 s, só quando pedido).
public enum NetworkQuality {
    public static func parse(_ data: Data) -> NetworkQualityResult? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let down = (json["dl_throughput"] as? NSNumber)?.doubleValue,
              let up = (json["ul_throughput"] as? NSNumber)?.doubleValue else { return nil }
        let number = { (key: String) in (json[key] as? NSNumber)?.doubleValue }
        let rpm = number("responsiveness") ?? {
            let parts = [number("dl_responsiveness"), number("ul_responsiveness")].compactMap { $0 }
            return parts.isEmpty ? nil : parts.reduce(0, +) / Double(parts.count)
        }()
        return NetworkQualityResult(downloadBitsPerSecond: down, uploadBitsPerSecond: up, idleLatencyMs: number("base_rtt"),
                                    loadedLatencyMs: rpm.flatMap { $0 > 0 ? 60_000 / $0 : nil },
                                    interface: json["interface_name"] as? String)
    }

    public static func megabits(_ bitsPerSecond: Double) -> String {
        let m = bitsPerSecond / 1_000_000
        let digits = m < 10 ? 1 : 0
        return m.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "pt_BR"))) + " Mbps"
    }

    public struct Live: Sendable, Equatable {
        public var downloadMbps: Double
        public var uploadMbps: Double
        public init(downloadMbps: Double, uploadMbps: Double) { self.downloadMbps = downloadMbps; self.uploadMbps = uploadMbps }
    }

    public enum Phase: Sendable, Equatable { case download, upload }

    /// "Downlink: 544.973 Mbps, 0 RPM - Uplink: 0.000 Mbps, 0 RPM" (a linha que o teste reescreve ~5x por segundo).
    public static func parseProgress(_ line: String) -> Live? {
        let clean = line.replacingOccurrences(of: "\u{1B}\\[[0-9;]*[A-Za-z]", with: "", options: .regularExpression)
        let pattern = #"Downlink: ([\d.]+) ([GMK])bps.*Uplink: ([\d.]+) ([GMK])bps"#
        guard let match = clean.range(of: pattern, options: .regularExpression) else { return nil }
        let parts = clean[match].components(separatedBy: CharacterSet(charactersIn: " ,")).filter { !$0.isEmpty }
        // ["Downlink:", "544.973", "Mbps", "0", "RPM", "-", "Uplink:", "0.000", "Mbps"]
        guard let downIndex = parts.firstIndex(of: "Downlink:"), let upIndex = parts.firstIndex(of: "Uplink:"),
              let down = Double(parts[downIndex + 1]), let up = Double(parts[upIndex + 1]) else { return nil }
        return Live(downloadMbps: down * scale(parts[downIndex + 2]), uploadMbps: up * scale(parts[upIndex + 2]))
    }

    private static func scale(_ unit: String) -> Double {
        switch unit.first { case "G": 1_000; case "K": 0.001; default: 1 }
    }

    /// O resumo do fim do teste.
    public static func parseSummary(_ lines: [String]) -> NetworkQualityResult? {
        func value(_ prefix: String) -> String? {
            lines.first { $0.contains(prefix) }.map { String($0[$0.range(of: prefix)!.upperBound...]).trimmingCharacters(in: .whitespaces) }
        }
        func mbps(_ text: String?) -> Double? {
            guard let parts = text?.split(separator: " "), parts.count >= 2, let v = Double(parts[0]) else { return nil }
            return v * scale(String(parts[1])) * 1_000_000
        }
        func responsiveness(_ text: String?) -> (NetworkQualityResult.Rating?, Double?) {
            guard let text else { return (nil, nil) }
            let rating: NetworkQualityResult.Rating? = text.hasPrefix("High") ? .high : text.hasPrefix("Medium") ? .medium : text.hasPrefix("Low") ? .low : nil
            let ms = text.range(of: #"\(([\d.]+) milliseconds"#, options: .regularExpression)
                .flatMap { Double(text[$0].dropFirst().split(separator: " ")[0]) }
            return (rating, ms)
        }
        guard let down = mbps(value("Downlink capacity:")), let up = mbps(value("Uplink capacity:")) else { return nil }
        let downResp = responsiveness(value("Downlink Responsiveness:")), upResp = responsiveness(value("Uplink Responsiveness:"))
        let idle = value("Idle Latency:").flatMap { Double($0.split(separator: " ")[0]) }
        return NetworkQualityResult(downloadBitsPerSecond: down, uploadBitsPerSecond: up, idleLatencyMs: idle,
                                    loadedLatencyMs: [downResp.1, upResp.1].compactMap { $0 }.max(), interface: nil,
                                    rating: [downResp.0, upResp.0].compactMap { $0 }.min())
    }

    /// Progresso estimado pela fase real e pela duração típica de cada uma (~11 s de download, ~14 s de upload).
    public static func progress(phase: Phase, elapsed: Double) -> Double {
        switch phase {
        case .download: 0.46 * min(max(elapsed, 0) / 11, 1)
        case .upload: 0.48 + 0.5 * min(max(elapsed, 0) / 14, 0.96)
        }
    }

    /// Roda o teste em sequência (download e depois upload) num pseudo-terminal, que é o que faz o
    /// networkQuality mandar a velocidade ao vivo. `onUpdate` recebe cada leitura. Cancelar a Task encerra o processo.
    public static func runLive(onUpdate: @escaping @Sendable (Live, Phase) -> Void) async -> NetworkQualityResult? {
        var master: Int32 = 0, slave: Int32 = 0
        guard openpty(&master, &slave, nil, nil, nil) == 0 else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        process.arguments = ["-s"]
        let terminal = FileHandle(fileDescriptor: slave, closeOnDealloc: false)
        process.standardOutput = terminal
        process.standardError = terminal
        do { try process.run() } catch { close(master); close(slave); return nil }
        close(slave)
        let masterFD = master
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    var pending = "", lines: [String] = []
                    var buffer = [UInt8](repeating: 0, count: 4_096)
                    while true {
                        let n = read(masterFD, &buffer, buffer.count)
                        guard n > 0 else { break }
                        pending += String(decoding: buffer[0..<n], as: UTF8.self)
                        let pieces = pending.components(separatedBy: CharacterSet(charactersIn: "\r\n"))
                        pending = pieces.last ?? ""
                        for piece in pieces.dropLast() where !piece.isEmpty {
                            lines.append(piece)
                            if let live = parseProgress(piece) { onUpdate(live, live.uploadMbps > 0 ? .upload : .download) }
                        }
                    }
                    close(masterFD)
                    process.waitUntilExit()
                    lines.append(pending)
                    continuation.resume(returning: process.terminationStatus == 0 ? parseSummary(lines) : nil)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }

    /// Roda o teste; cancelar a Task encerra o processo.
    public static func run() async -> NetworkQualityResult? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        process.arguments = ["-c"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                process.terminationHandler = { _ in
                    continuation.resume(returning: parse(pipe.fileHandleForReading.readDataToEndOfFile()))
                }
                do { try process.run() } catch { process.terminationHandler = nil; continuation.resume(returning: nil) }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }
}
