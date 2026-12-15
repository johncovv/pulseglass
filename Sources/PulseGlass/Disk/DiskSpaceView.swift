import SwiftUI
import PulseCore

// MARK: Estilo da janela

/// Fundo da janela: roxo no canto de cima, petróleo no de baixo.
struct DiskBackground: View {
    var body: some View {
        ZStack {
            Palette.rgb(0x14121D)
            RadialGradient(colors: [Palette.rgb(0x3A2A70), .clear], center: UnitPoint(x: 0.18, y: 0), startRadius: 0, endRadius: 700)
            RadialGradient(colors: [Palette.rgb(0x0E4A5A), .clear], center: UnitPoint(x: 1, y: 1), startRadius: 0, endRadius: 650)
        }
    }
}

enum DiskStyle {
    static let secondary = Color.white.opacity(0.6)
    static let tertiary = Color.white.opacity(0.42)
}

/// Cartão translúcido da janela de disco.
struct GlassCard: ViewModifier {
    var radius: CGFloat = 16
    var tint: Color? = nil
    func body(content: Content) -> some View {
        content
            .background(tint.map { AnyShapeStyle($0.opacity(0.22)) } ?? AnyShapeStyle(Color.white.opacity(0.07)), in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Color.white.opacity(0.1)))
    }
}

extension View {
    func glassCard(radius: CGFloat = 16, tint: Color? = nil) -> some View { modifier(GlassCard(radius: radius, tint: tint)) }
}

struct GradientButtonStyle: ButtonStyle {
    var role: ButtonRole? = nil
    var prominent = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: prominent ? .semibold : .regular))
            .padding(.horizontal, 14).padding(.vertical, 6)
            .foregroundStyle(.white)
            .background(background, in: .rect(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(.rect(cornerRadius: 8))
    }
    private var background: AnyShapeStyle {
        if !prominent { return AnyShapeStyle(Color.white.opacity(0.12)) }
        if role == .destructive { return AnyShapeStyle(Palette.linear(.red)) }
        return AnyShapeStyle(LinearGradient(colors: [Palette.rgb(0x5E5CE6), Palette.rgb(0x0A84FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

// MARK: Raiz

struct DiskSpaceView: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            DiskSidebar().frame(width: 230)
            Group {
                switch model.section {
                case .home: HomeView()
                case .processes: ProcessesView()
                case .settings: SettingsView()
                case .network: NetworkToolView()
                case .trash: TrashToolView()
                case .caches: CachesToolView()
                case .overview, .explore:
                    switch model.phase {
                    case .idle: DiskIdleView()
                    case .scanning: DiskScanningView()
                    case .ready:
                        VStack(spacing: 0) {
                            DiskTabs().padding(.horizontal, 28).padding(.bottom, 14)
                            if model.section == .explore { DiskExploreView() } else { DiskOverviewView() }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, 14)
        .foregroundStyle(.white)
        .background(DiskBackground().ignoresSafeArea())
        .overlay(alignment: .top) { OutcomeBanner().padding(.top, 10) }
        .sheet(item: $model.review) { _ in ReviewSheet().environment(model) }
        .environment(\.colorScheme, .dark)
        .onChange(of: model.section, initial: true) { old, new in prepare(new, leaving: old) }
    }

    @Environment(TrashTool.self) private var trash
    @Environment(CacheCleaner.self) private var caches

    /// Cada ferramenta mede ao abrir e para de medir ao sair.
    private func prepare(_ section: DiskSpaceModel.Section, leaving old: DiskSpaceModel.Section) {
        if section == .trash || section == .home { trash.refresh() }
        if section == .caches { caches.scan() } else if old == .caches { caches.stopScan() }
    }
}

struct DiskSidebar: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            item("Início", "house", selected: model.section == .home) { model.section = .home }
            item("Processamento", "cpu", selected: model.section == .processes) { model.section = .processes }
            header("FERRAMENTAS")
            item("Espaço em disco", "chart.pie", selected: model.section == .overview || model.section == .explore) { model.section = .overview }
            item("Teste de rede", "speedometer", selected: model.section == .network) { model.section = .network }
            item("Lixo", "trash", selected: model.section == .trash) { model.section = .trash }
            item("Limpar caches", "sparkles", selected: model.section == .caches) { model.section = .caches }
            Spacer()
            item("Ajustes", "gearshape", selected: model.section == .settings) { model.section = .settings }
            PulseGlassBrand().padding(.horizontal, 12).padding(.top, 14)
        }
        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 16)
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.system(size: 11, weight: .semibold)).kerning(0.5).foregroundStyle(DiskStyle.tertiary)
            .padding(.horizontal, 12).padding(.top, 16).padding(.bottom, 4)
    }

    private func item(_ title: String, _ symbol: String, selected: Bool, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(selected ? Color.white.opacity(0.14) : .clear, in: .rect(cornerRadius: 9))
                .contentShape(.rect(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// Visão geral × mapa, dentro de Espaço em disco (o mapa só existe depois da análise).
struct DiskTabs: View {
    @Environment(DiskSpaceModel.self) private var model
    var body: some View {
        HStack(spacing: 2) {
            tab("Visão geral", .overview)
            tab("Explorar", .explore)
        }
        .padding(2)
        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 9))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tab(_ title: String, _ section: DiskSpaceModel.Section) -> some View {
        let selected = model.section == section
        return Button { model.section = section } label: {
            Text(title).font(.system(size: 13, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 14).padding(.vertical, 5)
                .background(selected ? Color.white.opacity(0.16) : .clear, in: .rect(cornerRadius: 7))
                .contentShape(.rect(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }
}

// MARK: Antes de analisar

struct DiskIdleView: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            CapacityDonut(segments: [], used: model.volume.used, total: model.volume.total, size: 200)
            VStack(spacing: 8) {
                Text(model.volume.name).font(.system(size: 28, weight: .bold))
                Text("\(Format.disk(model.volume.used)) usados de \(Format.disk(model.volume.total)) · \(Format.disk(model.volume.available)) livres")
                    .font(.system(size: 14)).foregroundStyle(DiskStyle.secondary)
            }
            Button("Analisar este Mac") { model.start() }
                .buttonStyle(GradientButtonStyle()).controlSize(.large)
            Text("Leva de alguns segundos a um minuto. O macOS pode pedir acesso às pastas Mesa, Documentos e Downloads: é para medir o que tem nelas. Nada é apagado sem a sua confirmação.")
                .font(.system(size: 12)).foregroundStyle(DiskStyle.tertiary).multilineTextAlignment(.center).frame(maxWidth: 460)
            Spacer()
        }
        .padding(40)
    }
}

// MARK: Analisando

struct DiskScanningView: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        HStack(spacing: 56) {
            BubbleMap(nodes: model.partial, color: model.color(for:), name: model.displayName, isSelected: { _ in false },
                      canSelect: { _ in false }, onTap: { _ in })
                .frame(width: 480, height: 440)
                .animation(.smooth, value: model.partial.map(\.path))
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Analisando o disco…").font(.system(size: 30, weight: .bold))
                    Text("As bolhas aparecem conforme as pastas são medidas.").font(.system(size: 14)).foregroundStyle(DiskStyle.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(Format.disk(model.scannedBytes)) de ~\(Format.disk(model.volume.used))").monospacedDigit()
                        Spacer()
                        Text(Format.percent(model.scanProgress))
                            .foregroundStyle(DiskStyle.secondary).monospacedDigit()
                    }
                    .font(.system(size: 13))
                    ProgressView(value: model.scanProgress)
                        .progressViewStyle(GradientProgressStyle())
                    Text(model.scanStep).font(.system(size: 12)).foregroundStyle(DiskStyle.tertiary)
                }
                HStack(spacing: 12) {
                    Button("Cancelar") { model.cancel() }.buttonStyle(GradientButtonStyle(prominent: false))
                    Text("É a única parte pesada: roda só agora e para se você cancelar ou fechar a janela.")
                        .font(.system(size: 12)).foregroundStyle(DiskStyle.tertiary).frame(maxWidth: 340, alignment: .leading)
                }
            }
            .frame(maxWidth: 440)
        }
        .padding(40)
    }
}

struct GradientProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(LinearGradient(colors: [Palette.rgb(0x5E5CE6), Palette.rgb(0x0A84FF), Palette.rgb(0x64D2FF)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(8, g.size.width * (configuration.fractionCompleted ?? 0)))
                    .animation(.smooth, value: configuration.fractionCompleted)
            }
        }
        .frame(height: 8)
    }
}

// MARK: Visão geral

struct DiskOverviewView: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero
                HStack(alignment: .firstTextBaseline) {
                    Text(model.reclaimable > 0 ? "Dá para liberar até \(Format.disk(model.reclaimable))" : "Nada grande para liberar")
                        .font(.system(size: 19, weight: .bold))
                    Spacer()
                    if !model.recommendations.isEmpty {
                        Button("Revisar tudo…") { model.reviewAll() }.buttonStyle(GradientButtonStyle())
                    }
                }
                .padding(.horizontal, 4)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(model.recommendations) { rec in
                        RecommendationCard(title: rec.title, symbol: rec.symbol, color: rec.group.color, bytes: rec.bytes, text: rec.summary,
                                           action: "Revisar…") { model.review(rec.group) }
                    }
                    if model.trashBytes > 0 {
                        RecommendationCard(title: "Lixo", symbol: "trash", color: .gray, bytes: model.trashBytes,
                                           text: "\(model.trashItems) \(model.trashItems == 1 ? "item que já está" : "itens que já estão") no Lixo e ainda ocupam espaço.",
                                           action: "Abrir Lixo…") { model.section = .trash }
                    }
                    ExploreCard()
                }
            }
            .padding(.horizontal, 28).padding(.bottom, 28).padding(.top, 6)
        }
        .scrollIndicators(.never)
    }

    private var hero: some View {
        HStack(spacing: 34) {
            CapacityDonut(segments: model.categories.map { ($0.color, $0.bytes) }, used: model.volume.used, total: model.volume.total, size: 190)
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.volume.name).font(.system(size: 28, weight: .bold)).lineLimit(1)
                        Text("\(Format.disk(model.volume.used)) usados de \(Format.disk(model.volume.total))")
                            .font(.system(size: 14)).foregroundStyle(DiskStyle.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Button("Analisar de novo") { model.start() }.buttonStyle(GradientButtonStyle(prominent: false))
                        if let at = model.scannedAt {
                            Text("Analisado \(Self.relative(at)) · levou \(Int(model.scanSeconds.rounded())) s")
                                .font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary)
                        }
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18, alignment: .leading), count: 4), alignment: .leading, spacing: 14) {
                    ForEach(model.categories) { cat in legend(cat.name, cat.color, cat.bytes) }
                    legend("Livre", .white.opacity(0.3), model.volume.available)
                }
            }
        }
        .padding(24)
        .glassCard(radius: 18)
    }

    static func relative(_ date: Date) -> String {
        let minutes = Int(Date().timeIntervalSince(date) / 60)
        if minutes < 1 { return "agora há pouco" }
        if minutes < 60 { return "há \(minutes) min" }
        return "às " + date.formatted(date: .omitted, time: .shortened)
    }

    private func legend(_ name: String, _ color: Color, _ bytes: Int64) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(name).lineLimit(1)
            }
            .font(.system(size: 13)).foregroundStyle(DiskStyle.secondary)
            Text(Format.disk(bytes)).font(.system(size: 17, weight: .semibold)).monospacedDigit()
        }
    }
}

struct RecommendationCard: View {
    var title: String
    var symbol: String
    var color: Color
    var bytes: Int64
    var text: String
    var action: String
    var perform: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ToolIcon(symbol: symbol, color: color, size: 34)
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            Text(Format.disk(bytes)).font(.system(size: 24, weight: .bold)).monospacedDigit()
            Text(text).font(.system(size: 12)).foregroundStyle(DiskStyle.secondary).lineSpacing(2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Button(action, action: perform).buttonStyle(GradientButtonStyle(prominent: false))
        }
        .padding(18)
        .frame(height: 196)
        .glassCard()
    }
}

struct ExploreCard: View {
    @Environment(DiskSpaceModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "circle.grid.2x2").font(.system(size: 17, weight: .semibold))
                    .frame(width: 34, height: 34).background(Color.white.opacity(0.2), in: .rect(cornerRadius: 10))
                Text("Explorar o disco").font(.system(size: 14, weight: .semibold))
            }
            Text("Veja cada pasta como uma bolha do tamanho que ocupa, entre nelas e vá marcando o que quer remover.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.85)).lineSpacing(2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Button("Abrir mapa ›") { model.section = .explore }.buttonStyle(GradientButtonStyle(prominent: false))
        }
        .padding(18)
        .frame(height: 196)
        .background(LinearGradient(colors: [Palette.rgb(0x5E5CE6).opacity(0.55), Palette.rgb(0x0A84FF).opacity(0.35)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.18)))
    }
}

/// Rosca do disco: segmentos por categoria e o livre no fim. Sem categorias, só usado × livre.
struct CapacityDonut: View {
    var segments: [(Color, Int64)]
    var used: Int64
    var total: Int64
    var size: CGFloat

    var body: some View {
        let total = Double(max(total, 1))
        let parts: [(Color, Double)] = segments.isEmpty
            ? [(.indigo, Double(used) / total)]
            : segments.map { ($0.0, Double($0.1) / total) }
        ZStack {
            Circle().stroke(Color.white.opacity(0.1), lineWidth: size * 0.12)
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                let start = parts.prefix(index).reduce(0) { $0 + $1.1 }
                Circle()
                    .trim(from: min(start, 1), to: min(start + part.1, 1))
                    .stroke(part.0, style: StrokeStyle(lineWidth: size * 0.12, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text(Format.disk(max(0, Int64(total) - used))).font(.system(size: size * 0.15, weight: .bold)).monospacedDigit()
                Text("livres").font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Aviso rápido do que foi removido.
struct OutcomeBanner: View {
    @Environment(DiskSpaceModel.self) private var model
    var body: some View {
        if let outcome = model.outcome {
            HStack(spacing: 10) {
                let warn = outcome.failed + outcome.partial + outcome.skippedOpen > 0
                Image(systemName: warn ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(warn ? .orange : .green)
                Text(text(outcome)).font(.system(size: 13))
                Button { model.outcome = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(.plain).foregroundStyle(DiskStyle.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Palette.rgb(0x2A2738), in: .capsule)
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.15)))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func text(_ o: DiskSpaceModel.Outcome) -> String {
        if o.emptiedTrash { return "Lixo esvaziado." }
        var s = o.how == .trash
            ? "\(o.count) \(o.count == 1 ? "item movido" : "itens movidos") para o Lixo (\(Format.disk(o.bytes))). O espaço volta ao esvaziar o Lixo."
            : "\(Format.disk(o.bytes)) liberados."
        if o.skippedOpen > 0 { s += " \(o.skippedOpen) \(o.skippedOpen == 1 ? "estava aberto e ficou" : "estavam abertos e ficaram") de fora." }
        if o.partial > 0 { s += " \(o.partial) só em parte (arquivos bloqueados); analise de novo para atualizar." }
        if o.failed > 0 { s += " \(o.failed) não \(o.failed == 1 ? "pôde" : "puderam") ser removidos." }
        return s
    }
}

/// Rodapé da barra lateral: marca sem placa, nome e versão, discretos.
struct PulseGlassBrand: View {
    var body: some View {
        HStack(spacing: 7) {
            PulseGlassMark().frame(width: 16, height: 16)
            Text("PulseGlass").font(.system(size: 12, weight: .semibold))
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                Text(version).font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary).monospacedDigit()
            }
        }
        .foregroundStyle(DiskStyle.secondary)
    }
}
