import AppKit
import SwiftUI
import PulseCore

/// Quem mais usa o recurso do card clicado, com rolagem e atualização ao vivo enquanto está aberto.
struct ProcessDetailView: View {
    var detail: ProcessDetail
    @Environment(MetricsStore.self) private var store
    @Environment(PanelRouter.self) private var router
    @Environment(AppActions.self) private var actions
    /// Linha aberta com as ações de sair; `force` = pedindo confirmação para forçar.
    @State private var acting: (name: String, force: Bool)?
    private var monitor: ProcessMonitor { router.processes }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            summaryCard
            list
            footer
        }
        .padding(12)
    }

    private var header: some View { RouteHeader(title: title, trailing: summary) }

    /// Mini-anel do recurso e o que a lista mostra.
    private var summaryCard: some View {
        HStack(spacing: 12) {
            if let fraction = headlineFraction {
                Ring(fraction: fraction, color: color, value: Format.percent(fraction), label: "")
                    .scaleEffect(0.78).frame(width: 46, height: 46)
            } else {
                ToolIcon(symbol: "internaldrive", color: .cyan, size: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(subtitle).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text(caption).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12))
    }

    private var headlineFraction: Double? {
        switch detail {
        case .cpu: store.cpu?.total
        case .gpu: store.gpu?.utilization
        case .memory: store.memory?.fraction
        case .disk: nil
        }
    }

    private var caption: String {
        switch detail {
        case .memory: "Somados por app · atualiza a cada 2 s"
        case .cpu: "% da máquina inteira · atualiza a cada 2 s"
        default: "Somados por app · atualiza a cada 2 s"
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
                    VStack(spacing: 6) {
                        ForEach(apps) { app in row(app, top: top) }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.automatic)
            }
        } else {
            // A primeira leitura de CPU/GPU/disco precisa de duas amostras com 1 s entre elas: a barra mostra esse segundo.
            TimelineView(.periodic(from: .now, by: 0.05)) { context in
                let value = min(context.date.timeIntervalSince(monitor.startedAt) / (detail.isDelta ? 1.1 : 0.3), 1)
                VStack(spacing: 8) {
                    Text("Medindo os apps…").font(.caption).foregroundStyle(.secondary)
                    ProgressView(value: value).frame(width: 160)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func row(_ app: AppUsage, top: Double) -> some View {
        let running = app.runningApp
        return VStack(spacing: 6) {
            Button { if running != nil { acting = acting?.name == app.id ? nil : (app.id, false) } } label: {
                rowContent(app, top: top, canQuit: running != nil).contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let running, let acting, acting.name == app.id { quitActions(running, force: acting.force) }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 10))
    }

    /// "Sair" pede ao app para fechar (ele pode perguntar se quer salvar); "Forçar" só depois de confirmar.
    @ViewBuilder private func quitActions(_ app: NSRunningApplication, force: Bool) -> some View {
        if force {
            VStack(alignment: .leading, spacing: 6) {
                Text("Forçar a saída perde o que não foi salvo.").font(.caption2).foregroundStyle(.secondary)
                HStack {
                    SecondaryButton(title: "Cancelar") { acting = nil }
                    ToolButton(title: "Forçar saída", role: .destructive) { app.forceTerminate(); acting = nil }
                }
            }
        } else {
            HStack {
                SecondaryButton(title: "Forçar…") { acting?.force = true }
                ToolButton(title: "Sair") { app.terminate(); acting = nil }
            }
        }
    }

    private func rowContent(_ app: AppUsage, top: Double, canQuit: Bool) -> some View {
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
            if canQuit {
                Image(systemName: "ellipsis.circle").font(.system(size: 12)).foregroundStyle(.tertiary)
            }
        }
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline) {
            if detail != .gpu {
                Text("Só processos do seu usuário; os do sistema exigem admin.")
                    .font(.caption2).foregroundStyle(.tertiary).lineLimit(2)
            }
            Spacer()
            if detail == .cpu {
                Button { actions.openTool(.processes) } label: {
                    Label("Ver núcleos", systemImage: "square.grid.3x3").font(.caption).foregroundStyle(.tint)
                }
                .buttonStyle(.plain)
            }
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
        case .cpu: "Apps usando CPU agora"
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

    /// CPU/GPU contra a máquina inteira; memória e disco contra o maior da lista.
    private func fraction(_ app: AppUsage, top: Double) -> Double {
        switch detail {
        case .cpu, .gpu: value(app)
        case .memory, .disk: top > 0 ? value(app) / top : 0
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
