import SwiftUI
import PulseCore

/// Título e explicação de cada ferramenta da janela.
struct SectionTitle: View {
    var title: String
    var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 28, weight: .bold))
            Text(text).font(.system(size: 13)).foregroundStyle(DiskStyle.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Barra com porcentagem e uma linha de status (sempre progresso de verdade).
struct LabeledProgress: View {
    var value: Double
    var status: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(status).font(.system(size: 13)).monospacedDigit()
                Spacer()
                Text(Format.percent(value)).font(.system(size: 13)).foregroundStyle(DiskStyle.secondary).monospacedDigit()
            }
            ProgressView(value: min(max(value, 0), 1)).progressViewStyle(GradientProgressStyle())
        }
    }
}

// MARK: Teste de rede

struct NetworkToolView: View {
    @Environment(NetworkTester.self) private var tester

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SectionTitle(title: "Teste de rede",
                         text: "Mede velocidade e latência com os servidores da Apple (networkQuality). Leva uns 25 segundos e usa bastante a rede enquanto roda.")
            switch tester.state {
            case .idle: idle
            case .running: running
            case .done(let result): done(result)
            case .failed: failed
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 28)
    }

    private var idle: some View {
        HStack(spacing: 28) {
            SpeedGauge(mbps: 0, scale: 500, label: "Mbps").frame(width: 220, height: 200).opacity(0.5)
            VStack(alignment: .leading, spacing: 14) {
                Text("Pronto para medir").font(.system(size: 20, weight: .semibold))
                Text("Primeiro o download, depois o upload. A velocidade aparece ao vivo enquanto o teste roda.")
                    .font(.system(size: 13)).foregroundStyle(DiskStyle.secondary)
                Button("Iniciar teste") { tester.start() }.buttonStyle(GradientButtonStyle())
            }
            Spacer(minLength: 0)
        }
        .padding(26).glassCard(radius: 18)
    }

    private var running: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let elapsed = context.date.timeIntervalSince(tester.phaseStart)
            let progress = NetworkQuality.progress(phase: tester.phase, elapsed: elapsed)
            let peak = max(tester.downloadHistory.max() ?? 0, tester.uploadHistory.max() ?? 0)
            VStack(spacing: 18) {
                HStack(spacing: 30) {
                    SpeedGauge(mbps: tester.currentMbps, scale: SpeedGauge.scale(for: peak),
                               label: tester.phase == .download ? "Mbps · download" : "Mbps · upload",
                               color: tester.phase == .download ? .blue : .green)
                        .frame(width: 240, height: 210)
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 10) {
                            phaseChip("Download", done: tester.phase == .upload, active: tester.phase == .download)
                            phaseChip("Upload", done: false, active: tester.phase == .upload)
                            phaseChip("Resultado", done: false, active: false)
                        }
                        LabeledProgress(value: progress, status: tester.phase == .download ? "Medindo download…" : "Medindo upload…")
                        Button("Cancelar") { tester.cancel() }.buttonStyle(GradientButtonStyle(prominent: false))
                    }
                }
                .padding(24).glassCard(radius: 18)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 16) {
                        legend("Download", .blue, tester.live.downloadMbps)
                        legend("Upload", .green, tester.live.uploadMbps)
                        Spacer()
                    }
                    ZStack {
                        Sparkline(values: tester.downloadHistory, color: Palette.rgb(0x64D2FF), range: 0...max(peak, 1))
                        Sparkline(values: tester.uploadHistory, color: Palette.rgb(0x30D158), range: 0...max(peak, 1))
                    }
                    .frame(height: 90)
                }
                .padding(20).glassCard(radius: 18)
            }
        }
    }

    private func done(_ r: NetworkQualityResult) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                resultCard("Download", NetworkQuality.megabits(r.downloadBitsPerSecond), "arrow.down", .blue)
                resultCard("Upload", NetworkQuality.megabits(r.uploadBitsPerSecond), "arrow.up", .green)
                resultCard("Latência em repouso", r.idleLatencyMs.map { "\(Int($0.rounded())) ms" } ?? "—", "timer", .indigo)
                resultCard("Com a rede ocupada", r.loadedLatencyMs.map { "\(Int($0.rounded())) ms" } ?? "—", "waveform.path", .orange)
            }
            if let rating = r.rating {
                HStack(spacing: 12) {
                    Image(systemName: rating == .high ? "checkmark.seal.fill" : rating == .medium ? "exclamationmark.circle.fill" : "xmark.octagon.fill")
                        .font(.system(size: 22)).foregroundStyle(rating == .high ? .green : rating == .medium ? .orange : .red)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Responsividade \(rating.title.lowercased())").font(.system(size: 15, weight: .semibold))
                        Text(ratingText(rating)).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
                    }
                    Spacer()
                }
                .padding(18).glassCard(radius: 16)
            }
            Button("Testar de novo") { tester.start() }.buttonStyle(GradientButtonStyle())
        }
    }

    private var failed: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Não deu para testar. Verifique a conexão e tente de novo.", systemImage: "wifi.exclamationmark")
                .font(.system(size: 14))
            Button("Tentar de novo") { tester.start() }.buttonStyle(GradientButtonStyle())
        }
        .padding(24).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
    }

    private func ratingText(_ rating: NetworkQualityResult.Rating) -> String {
        switch rating {
        case .high: "A conexão aguenta chamadas de vídeo e jogos mesmo com outros usando a rede."
        case .medium: "Chamadas de vídeo e jogos podem travar quando alguém está baixando algo."
        case .low: "A conexão trava com a rede ocupada. Tente perto do roteador ou por cabo."
        }
    }

    private func phaseChip(_ title: String, done: Bool, active: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: done ? "checkmark.circle.fill" : active ? "circle.dotted.circle" : "circle")
                .foregroundStyle(done ? .green : active ? Palette.rgb(0x64D2FF) : DiskStyle.tertiary)
                .symbolEffect(.pulse, isActive: active)
            Text(title).font(.system(size: 12, weight: active ? .semibold : .regular))
                .foregroundStyle(active || done ? .white : DiskStyle.tertiary)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.white.opacity(active ? 0.12 : 0.05), in: .capsule)
    }

    private func legend(_ title: String, _ color: Color, _ mbps: Double) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).foregroundStyle(DiskStyle.secondary)
            Text(mbps > 0 ? "\(Int(mbps.rounded())) Mbps" : "—").monospacedDigit()
        }
        .font(.system(size: 12))
    }

    private func resultCard(_ title: String, _ value: String, _ symbol: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ToolIcon(symbol: symbol, color: color, size: 30)
            Text(title).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary).lineLimit(1)
            Text(value).font(.system(size: 24, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 16)
    }
}

/// Velocímetro: arco de 270° com o valor atual no meio.
struct SpeedGauge: View {
    var mbps: Double
    var scale: Double
    var label: String
    var color: Color = .blue

    static func scale(for peak: Double) -> Double {
        [100, 250, 500, 1_000, 2_500, 5_000, 10_000].first { peak * 1.1 <= $0 } ?? 10_000
    }

    var body: some View {
        let fraction = min(max(mbps / scale, 0), 1)
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(Color.white.opacity(0.1), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * max(fraction, 0.005))
                .stroke(AngularGradient(colors: Palette.colors(color), center: .center, startAngle: .degrees(0), endAngle: .degrees(270 * fraction)),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
                .animation(.smooth(duration: 0.25), value: fraction)
            VStack(spacing: 2) {
                Text("\(Int(mbps.rounded()))").font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                    .contentTransition(.numericText(value: mbps)).animation(.smooth(duration: 0.25), value: mbps)
                Text(label).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
            }
            Text("0").font(.system(size: 10)).foregroundStyle(DiskStyle.tertiary).offset(x: -70, y: 82)
            Text("\(Int(scale))").font(.system(size: 10)).foregroundStyle(DiskStyle.tertiary).offset(x: 70, y: 82)
        }
        .padding(10)
    }
}

// MARK: Lixo

struct TrashToolView: View {
    @Environment(TrashTool.self) private var trash
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SectionTitle(title: "Lixo", text: "Itens que já estão no Lixo continuam ocupando espaço até você esvaziar.")
            summary
            if let entries = trash.entries, !entries.isEmpty, !trash.isEmptying {
                biggest(entries)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 28)
        .alert("Esvaziar o Lixo?", isPresented: $confirming) {
            Button("Cancelar", role: .cancel) {}
            Button("Esvaziar", role: .destructive) { trash.empty() }
        } message: {
            Text("\(trash.count) \(trash.count == 1 ? "item" : "itens") (\(Format.disk(trash.bytes))) serão apagados de vez. Isso não pode ser desfeito.")
        }
    }

    private var summary: some View {
        HStack(spacing: 24) {
            ToolIcon(symbol: trash.count == 0 && trash.entries != nil ? "trash" : "trash.fill", color: .gray, size: 64)
            VStack(alignment: .leading, spacing: 12) {
                if trash.isEmptying {
                    LabeledProgress(value: Double(trash.emptied) / Double(max(trash.count, 1)),
                                    status: "Apagando \(trash.emptied) de \(trash.count) · \(Format.disk(trash.freedBytes)) liberados")
                } else if let entries = trash.entries {
                    if entries.isEmpty {
                        Text("O Lixo está vazio").font(.system(size: 22, weight: .semibold))
                        if let freed = trash.lastFreed {
                            Label("\(Format.disk(freed)) liberados\(trash.failed > 0 ? " · \(trash.failed) itens não puderam ser apagados" : "")",
                                  systemImage: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(.green)
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(Format.disk(trash.bytes)).font(.system(size: 30, weight: .bold)).monospacedDigit()
                            Text("em \(entries.count) \(entries.count == 1 ? "item" : "itens")").font(.system(size: 14)).foregroundStyle(DiskStyle.secondary)
                        }
                        if trash.isMeasuring {
                            LabeledProgress(value: Double(trash.measured) / Double(max(entries.count, 1)),
                                            status: "Medindo \(trash.measured) de \(entries.count) itens")
                        } else {
                            Button("Esvaziar Lixo…") { confirming = true }.buttonStyle(GradientButtonStyle(role: .destructive))
                        }
                    }
                } else {
                    LabeledProgress(value: 0, status: "Abrindo o Lixo…")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(26).glassCard(radius: 18)
    }

    private func biggest(_ entries: [TrashTool.Entry]) -> some View {
        let sorted = entries.sorted { ($0.size ?? 0) > ($1.size ?? 0) }.prefix(8)
        return VStack(alignment: .leading, spacing: 4) {
            Text("MAIORES ITENS").font(.system(size: 11, weight: .semibold)).kerning(0.5).foregroundStyle(DiskStyle.tertiary)
                .padding(.bottom, 6)
            ForEach(Array(sorted), id: \.url) { entry in
                HStack {
                    Image(systemName: entry.url.hasDirectoryPath ? "folder" : "doc").foregroundStyle(DiskStyle.tertiary).frame(width: 18)
                    Text(entry.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(entry.size.map(Format.disk) ?? "medindo…").foregroundStyle(DiskStyle.secondary).monospacedDigit()
                }
                .font(.system(size: 13)).padding(.vertical, 5)
            }
            if entries.count > sorted.count {
                Text("e mais \(entries.count - sorted.count)").font(.system(size: 12)).foregroundStyle(DiskStyle.tertiary).padding(.top, 4)
            }
        }
        .padding(20).glassCard(radius: 18)
    }
}

// MARK: Limpar caches

struct CachesToolView: View {
    @Environment(CacheCleaner.self) private var cleaner
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionTitle(title: "Limpar caches",
                         text: "Arquivos temporários que os apps e ferramentas recriam quando precisam. Documentos e fotos não são tocados.")
            header
            if !cleaner.rows.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        section("APPS", cleaner.rows(in: .apps))
                        section("DESENVOLVIMENTO", cleaner.rows(in: .development))
                    }
                }
                .scrollIndicators(.never)
            } else if !cleaner.isScanning {
                Label("Nenhum cache grande encontrado neste Mac.", systemImage: "checkmark.circle").font(.system(size: 14))
                    .foregroundStyle(DiskStyle.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28).padding(.top, 6).padding(.bottom, 28)
        .alert("Limpar \(Format.disk(cleaner.selectedBytes)) de caches?", isPresented: $confirming) {
            Button("Cancelar", role: .cancel) {}
            Button("Limpar", role: .destructive) { cleaner.clean() }
        } message: {
            Text("Os apps recriam o que precisarem; o próximo uso pode ser um pouco mais lento.")
        }
    }

    private var header: some View {
        HStack(spacing: 24) {
            ToolIcon(symbol: "sparkles", color: .orange, size: 64)
            VStack(alignment: .leading, spacing: 12) {
                if cleaner.isCleaning {
                    LabeledProgress(value: Double(cleaner.cleanedCount) / Double(max(cleaner.cleaningTotal, 1)),
                                    status: "Limpando \(cleaner.cleanedCount) de \(cleaner.cleaningTotal) · \(Format.disk(cleaner.cleanedBytes))")
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Format.disk(cleaner.totalBytes)).font(.system(size: 30, weight: .bold)).monospacedDigit()
                        Text("em \(cleaner.visibleRows.count) \(cleaner.visibleRows.count == 1 ? "cache" : "caches")").font(.system(size: 14)).foregroundStyle(DiskStyle.secondary)
                    }
                    if cleaner.isScanning {
                        LabeledProgress(value: Double(cleaner.measuredCount) / Double(max(cleaner.rows.count, 1)),
                                        status: "Medindo \(cleaner.measuredCount) de \(cleaner.rows.count) caches")
                    } else {
                        HStack(spacing: 12) {
                            Button("Limpar \(Format.disk(cleaner.selectedBytes))…") { confirming = true }
                                .buttonStyle(GradientButtonStyle(role: .destructive)).disabled(cleaner.selectedBytes == 0)
                                .opacity(cleaner.selectedBytes == 0 ? 0.5 : 1)
                            if let freed = cleaner.freed {
                                Label("\(Format.disk(freed)) liberados", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 13)).foregroundStyle(.green)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(26).glassCard(radius: 18)
    }

    @ViewBuilder private func section(_ title: String, _ rows: [CacheCleaner.Row]) -> some View {
        if !rows.isEmpty {
            Text(title).font(.system(size: 11, weight: .semibold)).kerning(0.5).foregroundStyle(DiskStyle.tertiary)
                .padding(.horizontal, 4).padding(.top, 8)
            ForEach(rows) { row($0) }
        }
    }

    private func row(_ row: CacheCleaner.Row) -> some View {
        Button { cleaner.toggle(row.id) } label: {
            HStack(spacing: 12) {
                CheckBox(state: row.selected ? .on : .off)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.cache.name).font(.system(size: 13, weight: .medium))
                    Text(row.appIsOpen ? "Está aberto: feche o app antes de limpar" : row.cache.detail)
                        .font(.system(size: 11)).foregroundStyle(row.appIsOpen ? AnyShapeStyle(.orange) : AnyShapeStyle(DiskStyle.secondary))
                }
                Spacer()
                Text(row.bytes.map(Format.disk) ?? "medindo…").font(.system(size: 13)).monospacedDigit()
                    .foregroundStyle(row.bytes == nil ? DiskStyle.tertiary : .white)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 12))
            .opacity(row.appIsOpen ? 0.6 : 1)
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(row.bytes == nil || row.appIsOpen || cleaner.isCleaning)
    }
}
