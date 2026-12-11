import AppKit
import Observation
import PulseCore

/// Coleta por processo só enquanto um detalhamento está aberto: ao fechar, a tarefa e o cache são descartados.
@MainActor @Observable
final class ProcessMonitor {
    private(set) var detail: ProcessDetail?
    /// `nil` enquanto a primeira leitura não chega.
    private(set) var apps: [AppUsage]?
    /// Quando o detalhamento abriu (a barra da primeira leitura conta a partir daqui).
    @ObservationIgnored private(set) var startedAt = Date()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var icons: [String: NSImage] = [:]

    func show(_ detail: ProcessDetail?) {
        guard detail != self.detail else { return }
        task?.cancel()
        self.detail = detail
        apps = nil
        startedAt = .now
        guard let detail else { icons = [:]; task = nil; return }
        task = Task { [weak self] in
            let sampler = ProcessSampler()
            var first = true
            while !Task.isCancelled {
                if let apps = await sampler.sample(detail), !Task.isCancelled { self?.apps = apps }
                try? await Task.sleep(for: .seconds(first && detail.isDelta ? 1 : 2), tolerance: .milliseconds(300))
                first = false
            }
        }
    }

    func icon(for app: AppUsage) -> NSImage? {
        guard let path = app.bundlePath else { return nil }
        if let cached = icons[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        icons[path] = image
        return image
    }
}
