import Foundation

public struct NetworkQualityResult: Sendable, Equatable {
    public var downloadBitsPerSecond: Double
    public var uploadBitsPerSecond: Double
    /// Latência com a rede parada (base RTT).
    public var idleLatencyMs: Double?
    /// Latência com a rede carregada (60000 / RPM): o que pesa em chamadas de vídeo e jogos.
    public var loadedLatencyMs: Double?
    public var interface: String?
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
