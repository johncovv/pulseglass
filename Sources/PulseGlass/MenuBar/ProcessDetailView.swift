import SwiftUI
import PulseCore

/// Quem mais usa o recurso do card clicado, com rolagem e atualização ao vivo enquanto está aberto.
struct ProcessDetailView: View {
    var detail: ProcessDetail
    @Environment(MetricsStore.self) private var store
    @Environment(ProcessMonitor.self) private var monitor
    @Environment(AppActions.self) private var actions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
            list
            footer
        }
        .padding(12)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button { monitor.show(nil) } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
                    Text("Painel")
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color.primary.opacity(0.08), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            Spacer()
            Text(title).font(.headline)
            Spacer()
            Text(summary).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                .frame(minWidth: 70, alignment: .trailing)
        }
    }

    @ViewBuilder private var list: some View {
        if let apps = monitor.apps {
            if apps.isEmpty {
                ContentUnavailableView(emptyText, systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let top = apps.map(value).max() ?? 1
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(apps) { app in row(app, top: top) }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.automatic)
            }
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func row(_ app: AppUsage, top: Double) -> some View {
        HStack(spacing: 8) {
            Group {
                if let icon = monitor.icon(for: app) {
                    Image(nsImage: icon).resizable()
                } else {
                    Image(systemName: "gearshape.fill").resizable().scaledToFit().padding(3).foregroundStyle(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            VStack(spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(app.name).lineLimit(1).truncationMode(.middle)
                    if app.processes > 1 {
                        Text("\(app.processes) processos").font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Text(formatted(app)).monospacedDigit()
                }
                .font(.caption)
                Bar(fraction: fraction(app, top: top), color: color)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 9))
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline) {
            if detail != .gpu {
                Text("Só processos do seu usuário; os do sistema exigem admin.")
                    .font(.caption2).foregroundStyle(.tertiary).lineLimit(2)
            }
            Spacer()
            Button { actions.openActivityMonitor() } label: {
                Label("Monitor de Atividade", systemImage: "arrow.up.forward.app").font(.caption).foregroundStyle(.tint)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Textos e valores por recurso

    private var title: String {
        switch detail { case .cpu: "Processador"; case .gpu: "GPU"; case .memory: "Memória"; case .disk: "Disco" }
    }

    private var subtitle: String {
        switch detail {
        case .cpu: "Apps usando CPU agora (% da máquina inteira)"
        case .gpu: "Apps usando a GPU agora"
        case .memory: "Apps usando 300 MB ou mais"
        case .disk: "Leitura e escrita por app agora"
        }
    }

    private var emptyText: String {
        switch detail {
        case .cpu: "Nenhum app usando CPU"
        case .gpu: "Nenhum app usando a GPU"
        case .memory: "Nenhum app acima de 300 MB"
        case .disk: "Nenhum app usando o disco"
        }
    }

    private var summary: String {
        switch detail {
        case .cpu: store.cpu.map { Format.percent($0.total) } ?? "—"
        case .gpu: store.gpu.map { Format.percent($0.utilization) } ?? "—"
        case .memory: store.memory.map { "\(Format.bytes(Int64($0.used))) de \(Format.bytes(Int64($0.total)))" } ?? "—"
        case .disk: store.disk.map { "↓\(Format.rate($0.readPerSecond))B/s ↑\(Format.rate($0.writePerSecond))B/s" } ?? "—"
        }
    }

    private var color: Color {
        switch detail { case .cpu: .blue; case .gpu: .purple; case .memory: .teal; case .disk: .cyan }
    }

    private func value(_ app: AppUsage) -> Double {
        switch detail {
        case .cpu: app.cpu
        case .gpu: app.gpu
        case .memory: Double(app.memory)
        case .disk: app.diskRead + app.diskWrite
        }
    }

    /// CPU/GPU/memória contra o total da máquina; disco contra o maior da lista.
    private func fraction(_ app: AppUsage, top: Double) -> Double {
        switch detail {
        case .cpu, .gpu: value(app)
        case .memory: Double(app.memory) / Double(max(store.memory?.total ?? 1, 1))
        case .disk: top > 0 ? value(app) / top : 0
        }
    }

    private func formatted(_ app: AppUsage) -> String {
        switch detail {
        case .cpu, .gpu:
            let p = value(app) * 100
            return p < 10 ? p.formatted(.number.precision(.fractionLength(1))) + "%" : "\(Int(p.rounded()))%"
        case .memory: return Format.bytes(Int64(app.memory))
        case .disk: return "↓\(Format.rate(app.diskRead))  ↑\(Format.rate(app.diskWrite))"
        }
    }
}
