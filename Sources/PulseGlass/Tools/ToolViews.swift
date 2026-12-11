import SwiftUI
import PulseCore

/// Atalhos das ferramentas no fim do painel geral.
struct ToolsModule: View {
    @Environment(PanelRouter.self) private var router
    @Environment(AppActions.self) private var actions
    var body: some View {
        HStack(spacing: 8) {
            tool("Rede", "speedometer", .cyan) { router.go(.network) }
            tool("Lixo", "trash", .gray) { router.go(.trash) }
            tool("Caches", "sparkles", .orange) { router.go(.caches) }
            tool("Disco", "internaldrive", .indigo) { actions.openDiskSpace() }
        }
    }

    private func tool(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ToolIcon(symbol: symbol, color: color)
                Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// Ícone branco num quadrado com gradiente (como os ícones dos Ajustes do Sistema).
struct ToolIcon: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 26
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color == .gray ? LinearGradient(colors: [Palette.rgb(0xA1A1AA), Palette.rgb(0x636366)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : Palette.linear(color), in: .rect(cornerRadius: size * 0.3))
    }
}

/// Cabeçalho das telas internas: voltar, título e um valor à direita.
struct RouteHeader: View {
    var title: String
    var trailing: String = ""
    @Environment(PanelRouter.self) private var router
    var body: some View {
        HStack(spacing: 6) {
            Button { router.go(nil) } label: {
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
            Text(trailing).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                .frame(minWidth: 70, alignment: .trailing)
        }
    }
}

/// Botão principal das ferramentas (com estado de confirmação feito por quem usa).
struct ToolButton: View {
    var title: String
    var role: ButtonRole? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.callout.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 7)
                .background(role == .destructive ? Palette.linear(.red) : LinearGradient(colors: [Palette.rgb(0x5E5CE6), Palette.rgb(0x0A84FF)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 9))
                .foregroundStyle(.white)
                .contentShape(.rect(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }
}

struct SecondaryButton: View {
    var title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.callout).frame(maxWidth: .infinity).padding(.vertical, 7)
                .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: 9))
                .contentShape(.rect(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }
}

// MARK: Teste de rede

struct NetworkTestView: View {
    @Environment(PanelRouter.self) private var router
    var body: some View {
        let tester = router.network
        VStack(alignment: .leading, spacing: 12) {
            RouteHeader(title: "Teste de rede")
            Text("Mede velocidade e latência com os servidores da Apple (networkQuality). Leva uns 15 segundos e usa a rede bastante enquanto roda.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            switch tester.state {
            case .idle:
                Spacer()
                Image(systemName: "speedometer").font(.system(size: 44, weight: .light)).foregroundStyle(.tint)
                    .frame(maxWidth: .infinity)
                Spacer()
                ToolButton(title: "Iniciar teste") { tester.start() }
            case .running:
                Spacer()
                VStack(spacing: 8) {
                    ProgressView().controlSize(.regular)
                    if let start = tester.startedAt {
                        Text(timerInterval: start...start.addingTimeInterval(60), countsDown: false)
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Text("Medindo…").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            case .done(let r):
                HStack(spacing: 10) {
                    big("Download", NetworkQuality.megabits(r.downloadBitsPerSecond), "arrow.down", .blue)
                    big("Upload", NetworkQuality.megabits(r.uploadBitsPerSecond), "arrow.up", .green)
                }
                Module(title: "Latência", symbol: "timer") {
                    InfoRow(label: "Em repouso", value: r.idleLatencyMs.map { "\(Int($0.rounded())) ms" } ?? "—")
                    InfoRow(label: "Com a rede ocupada", value: r.loadedLatencyMs.map { "\(Int($0.rounded())) ms" } ?? "—")
                    Text("A latência com a rede ocupada é o que trava chamadas de vídeo e jogos quando alguém está baixando algo.")
                        .font(.caption2).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                if let i = r.interface { InfoRow(label: "Interface", value: i) }
                Spacer()
                ToolButton(title: "Testar de novo") { tester.start() }
            case .failed:
                Spacer()
                Label("Não deu para testar. Verifique a conexão.", systemImage: "wifi.exclamationmark")
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
                ToolButton(title: "Tentar de novo") { tester.start() }
            }
        }
        .padding(12)
    }

    private func big(_ title: String, _ value: String, _ symbol: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(color)
            Text(value).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12))
    }
}

// MARK: Lixo

struct TrashView: View {
    @Environment(PanelRouter.self) private var router
    @State private var confirming = false
    var body: some View {
        let trash = router.trash
        VStack(alignment: .leading, spacing: 12) {
            RouteHeader(title: "Lixo")
            Spacer()
            VStack(spacing: 6) {
                Image(systemName: trash.items == 0 ? "trash" : "trash.fill").font(.system(size: 40)).foregroundStyle(.secondary)
                if let items = trash.items {
                    Text(items == 0 ? "O Lixo está vazio" : "\(items) \(items == 1 ? "item" : "itens")").font(.headline)
                    if items > 0 { Text(trash.bytes.map { Format.bytes($0) } ?? "medindo…").font(.callout).foregroundStyle(.secondary).monospacedDigit() }
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity)
            Spacer()
            if trash.failed {
                Text("O Finder não esvaziou o Lixo. Se o macOS perguntou sobre controlar o Finder, permita em Ajustes › Privacidade › Automação.")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if trash.isEmptying {
                ProgressView("Esvaziando…").controlSize(.small).frame(maxWidth: .infinity)
            } else if confirming {
                Text("Os itens serão apagados de vez. Isso não pode ser desfeito.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    SecondaryButton(title: "Cancelar") { confirming = false }
                    ToolButton(title: "Esvaziar", role: .destructive) { confirming = false; trash.empty() }
                }
            } else if (trash.items ?? 0) > 0 {
                ToolButton(title: "Esvaziar Lixo…", role: .destructive) { confirming = true }
            }
        }
        .padding(12)
    }
}

// MARK: Limpar caches

struct CachesView: View {
    @Environment(PanelRouter.self) private var router
    @State private var confirming = false
    var body: some View {
        let cleaner = router.caches
        VStack(alignment: .leading, spacing: 10) {
            RouteHeader(title: "Limpar caches")
            summary(cleaner)
            if let freed = cleaner.freed {
                Label("\(Format.bytes(freed)) liberados", systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(.green)
            }
            if cleaner.rows.isEmpty && !cleaner.isScanning {
                ContentUnavailableView("Nenhum cache encontrado", systemImage: "checkmark.circle").frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        section("APPS", cleaner.rows(in: .apps))
                        section("DESENVOLVIMENTO", cleaner.rows(in: .development))
                    }
                }
            }
            footer(cleaner)
        }
        .padding(12)
    }

    private func summary(_ cleaner: CacheCleaner) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(cleaner.isScanning && cleaner.totalBytes == 0 ? "—" : Format.bytes(cleaner.totalBytes))
                    .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                Text(cleaner.isScanning ? "medindo…" : "em \(cleaner.rows.count) caches").font(.caption).foregroundStyle(.secondary)
            }
            Text("Arquivos temporários que os apps recriam quando precisam. Documentos e fotos não são tocados.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 12))
    }

    @ViewBuilder private func section(_ title: String, _ rows: [CacheCleaner.Row]) -> some View {
        if !rows.isEmpty {
            Text(title).font(.system(size: 10, weight: .semibold)).kerning(0.4).foregroundStyle(.secondary)
                .padding(.horizontal, 4).padding(.top, 6)
            ForEach(rows) { row($0) }
        }
    }

    @ViewBuilder private func footer(_ cleaner: CacheCleaner) -> some View {
        if cleaner.isCleaning {
            ProgressView("Limpando…").controlSize(.small).frame(maxWidth: .infinity)
        } else if confirming {
            Text("Apagar \(Format.bytes(cleaner.selectedBytes)) de caches? Os apps recriam o que precisarem.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                SecondaryButton(title: "Cancelar") { confirming = false }
                ToolButton(title: "Limpar", role: .destructive) { confirming = false; cleaner.clean() }
            }
        } else if cleaner.selectedBytes > 0 {
            ToolButton(title: "Limpar \(Format.bytes(cleaner.selectedBytes))…") { confirming = true }
        }
    }

    private func row(_ row: CacheCleaner.Row) -> some View {
        Button { router.caches.toggle(row.id) } label: {
            HStack(spacing: 9) {
                Image(systemName: row.selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16)).foregroundStyle(row.selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.cache.name).font(.callout)
                    Text(row.appIsOpen ? "Está aberto: feche antes de limpar" : row.cache.detail)
                        .font(.caption2).foregroundStyle(row.appIsOpen ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).lineLimit(1)
                }
                Spacer()
                if let bytes = row.bytes {
                    Text(Format.bytes(bytes)).font(.caption).monospacedDigit()
                } else {
                    ProgressView().controlSize(.mini)
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 10))
            .opacity(row.appIsOpen ? 0.6 : 1)
            .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disabled(row.bytes == nil || row.appIsOpen || router.caches.isCleaning)
    }
}
