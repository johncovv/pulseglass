import SwiftUI
import ServiceManagement
import PulseCore

extension EnvironmentValues {
    /// Motor de métricas, para o painel inicial pedir só o que mostra e só enquanto está visível.
    @Entry var engine: Engine? = nil
}

/// Início da janela: o Mac agora, atalhos para as ferramentas e as permissões.
struct HomeView: View {
    @Environment(DiskSpaceModel.self) private var model
    @Environment(MetricsStore.self) private var store
    @Environment(\.engine) private var engine

    private static let metrics: Set<Metric> = SystemInfo.hasBattery ? [.cpu, .memory, .battery] : [.cpu, .memory]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                HStack(alignment: .top, spacing: 14) {
                    CPUCard()
                    MemoryCard()
                    if SystemInfo.hasBattery { BatteryCard() }
                    DiskCard()
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Ferramentas").font(.system(size: 17, weight: .bold))
                    QuickTools()
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Acessos").font(.system(size: 17, weight: .bold))
                    AccessCard()
                }
            }
            .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 28)
        }
        .scrollIndicators(.never)
        .onAppear { engine?.demand.set("window", metrics: Self.metrics) }
        .onDisappear { engine?.demand.remove("window") }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(MacStatus.modelName).font(.system(size: 28, weight: .bold)).lineLimit(1)
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                Text(details).font(.system(size: 13)).foregroundStyle(DiskStyle.secondary)
            }
        }
    }

    private var details: String {
        var parts = [MacStatus.systemVersion, "ligado há " + MacStatus.uptimeText(seconds: MacStatus.uptimeSeconds)]
        if let setup = MacStatus.setupDate {
            let days = Calendar.current.dateComponents([.day], from: setup, to: .now).day ?? 0
            parts.append("em uso desde \(setup.formatted(date: .abbreviated, time: .omitted)) (\(days) \(days == 1 ? "dia" : "dias"))")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: O Mac agora

/// Cartão de uma métrica ao vivo: título, valor grande, detalhe e algo visual embaixo.
private struct StatCard<Visual: View>: View {
    var title: String
    var symbol: String
    var color: Color
    var value: String
    var detail: String
    @ViewBuilder var visual: Visual

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ToolIcon(symbol: symbol, color: color, size: 24)
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary).lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            visual.frame(height: 34)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(radius: 16)
    }
}

private struct CPUCard: View {
    @Environment(MetricsStore.self) private var store
    @Environment(DiskSpaceModel.self) private var model
    var body: some View {
        let cpu = store.cpu
        Button { model.section = .processes } label: {
            StatCard(title: "CPU", symbol: "cpu", color: .blue, value: cpu.map { Format.percent($0.total) } ?? "–",
                     detail: cpu.map { $0.clusters.map { "\($0.name) \(Format.percent($0.usage))" }.joined(separator: " · ") } ?? "Lendo…") {
                LiveLine(values: store.history(.cpu).values, current: cpu?.total, color: .blue, line: Palette.rgb(0x64D2FF))
            }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .help("Ver núcleos e processos")
    }
}

private struct MemoryCard: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        let mem = store.memory
        StatCard(title: "Memória", symbol: "memorychip", color: .purple, value: mem.map { Format.percent($0.fraction) } ?? "–",
                 detail: mem.map { "\(Format.bytes(Int64($0.used))) de \(Format.bytes(Int64($0.total))) · pressão \(pressure($0.pressure))" } ?? "Lendo…") {
            LiveLine(values: store.history(.memory).values, current: mem?.fraction, color: .purple, line: Palette.rgb(0xFF6BD6))
        }
    }
    private func pressure(_ p: MemoryPressure) -> String {
        switch p { case .normal: "normal"; case .warning: "alta"; case .critical: "crítica" }
    }
}

private struct BatteryCard: View {
    @Environment(MetricsStore.self) private var store
    var body: some View {
        let b = store.battery
        StatCard(title: "Bateria", symbol: b?.isCharging == true ? "battery.100percent.bolt" : "battery.75percent", color: .green,
                 value: b.map { "\($0.percent)%" } ?? "–", detail: b.map(detail) ?? "Lendo…") {
            if let b { Bar(fraction: Double(b.percent) / 100, color: Thresholds.health(b.health) == .normal ? .green : .orange).frame(maxHeight: .infinity, alignment: .bottom) }
        }
    }

    private func detail(_ b: BatteryReading) -> String {
        var text = "Saúde \(Format.percent(b.health)) · \(b.cycleCount) \(b.cycleCount == 1 ? "ciclo" : "ciclos")"
        if let setup = MacStatus.setupDate, let pace = BatteryPace(cycles: b.cycleCount, since: setup) {
            text += " · \(pace.perDay.formatted(.number.precision(.fractionLength(2)))) ciclo/dia"
        }
        return text
    }
}

private struct DiskCard: View {
    @Environment(DiskSpaceModel.self) private var model
    var body: some View {
        let v = model.volume
        StatCard(title: "Disco", symbol: "internaldrive", color: .orange, value: Format.disk(v.available),
                 detail: "livres de \(Format.disk(v.total))") {
            Bar(fraction: Double(v.used) / Double(max(v.total, 1)), color: Thresholds.usage(Double(v.used) / Double(max(v.total, 1))) == .normal ? .orange : .red)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// Gráfico do histórico; até juntar duas leituras, mostra a barra do valor atual (nada de espaço vazio).
private struct LiveLine: View {
    var values: [Double]
    var current: Double?
    var color: Color
    var line: Color
    var body: some View {
        if values.count > 1 { Sparkline(values: values, color: line) }
        else { Bar(fraction: current ?? 0, color: color).frame(maxHeight: .infinity, alignment: .bottom) }
    }
}

// MARK: Ferramentas

private struct QuickTools: View {
    @Environment(DiskSpaceModel.self) private var model
    @Environment(NetworkTester.self) private var network
    @Environment(TrashTool.self) private var trash
    @Environment(CacheCleaner.self) private var caches

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 14) {
            tile("Espaço em disco", "chart.pie.fill", .indigo, diskStatus, model.phase == .ready ? "Ver análise" : "Analisar") {
                model.section = .overview
                if model.phase == .idle { model.start() }
            }
            tile("Teste de rede", "speedometer", .cyan, networkStatus, network.state == .running ? "Acompanhar" : "Testar") {
                model.section = .network
                if network.state != .running { network.start() }
            }
            tile("Lixo", "trash.fill", .gray, trashStatus, "Abrir") { model.section = .trash }
            tile("Limpar caches", "sparkles", .teal, cachesStatus, "Abrir") { model.section = .caches }
        }
    }

    private var diskStatus: String {
        switch model.phase {
        case .idle: "Veja o que ocupa espaço e o que dá para remover"
        case .scanning: "Analisando · \(Format.percent(model.scanProgress))"
        case .ready: model.reclaimable > 0 ? "Dá para liberar até \(Format.disk(model.reclaimable))" : "Nada grande para liberar"
        }
    }

    private var networkStatus: String {
        switch network.state {
        case .idle: "Velocidade e latência da sua internet"
        case .running: "Medindo · \(Int(network.currentMbps.rounded())) Mbps agora"
        case .done(let r): "↓ \(NetworkQuality.megabits(r.downloadBitsPerSecond)) · ↑ \(NetworkQuality.megabits(r.uploadBitsPerSecond))"
        case .failed: "O último teste não terminou"
        }
    }

    private var trashStatus: String {
        guard let entries = trash.entries else { return "Medindo…" }
        if entries.isEmpty { return "Vazio" }
        if trash.isMeasuring { return "Medindo \(trash.measured) de \(trash.count) itens" }
        return "\(Format.disk(trash.bytes)) em \(trash.count) \(trash.count == 1 ? "item" : "itens")"
    }

    private var cachesStatus: String {
        if caches.rows.isEmpty || caches.isScanning { return "Arquivos temporários de apps e ferramentas" }
        return "\(Format.disk(caches.totalBytes)) da última medição"
    }

    private func tile(_ title: String, _ symbol: String, _ color: Color, _ status: String, _ action: String,
                      perform: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ToolIcon(symbol: symbol, color: color, size: 34)
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(status).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary).monospacedDigit()
                .lineLimit(2, reservesSpace: true)
            Button(action, action: perform).buttonStyle(GradientButtonStyle(prominent: false))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 16)
    }
}

// MARK: Acessos

private struct AccessCard: View {
    @State private var fullDisk = FullDiskAccess.isGranted()
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(spacing: 0) {
            row(symbol: "externaldrive.fill.badge.checkmark", color: .blue, title: "Acesso Total ao Disco",
                text: "Sem ele, Mail, Mensagens, Safari e backups do iPhone ficam fora da análise de espaço.",
                status: fullDisk.map { $0 ? "Ativado" : "Desativado" } ?? "Não verificado", ok: fullDisk == true) {
                Button(fullDisk == true ? "Ajustes…" : "Ativar…") { NSWorkspace.shared.open(FullDiskAccess.settingsURL) }
                    .buttonStyle(GradientButtonStyle(prominent: fullDisk != true))
            }
            Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 60)
            row(symbol: "power", color: .green, title: "Abrir ao iniciar sessão",
                text: loginError ?? "O PulseGlass aparece na barra de menus assim que você entra no Mac.",
                status: launchAtLogin ? "Ativado" : "Desativado", ok: launchAtLogin) {
                Toggle("", isOn: $launchAtLogin).toggleStyle(.switch).labelsHidden()
            }
        }
        .glassCard(radius: 16)
        .onChange(of: launchAtLogin) { _, on in
            guard on != (SMAppService.mainApp.status == .enabled) else { return }
            do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); loginError = nil }
            catch { loginError = error.localizedDescription; launchAtLogin = SMAppService.mainApp.status == .enabled }
        }
        // Quem volta dos Ajustes do Sistema vê o estado novo sem reabrir a janela.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            fullDisk = FullDiskAccess.isGranted()
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func row<Control: View>(symbol: String, color: Color, title: String, text: String, status: String, ok: Bool,
                                    @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 14) {
            ToolIcon(symbol: symbol, color: color, size: 32)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(status).font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .foregroundStyle(ok ? Palette.rgb(0x30D158) : Palette.rgb(0xFF9F0A))
                        .background((ok ? Palette.rgb(0x30D158) : Palette.rgb(0xFF9F0A)).opacity(0.16), in: .capsule)
                }
                Text(text).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
            }
            Spacer()
            control()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }
}
