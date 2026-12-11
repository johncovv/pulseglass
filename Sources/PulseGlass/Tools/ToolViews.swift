import SwiftUI
import PulseCore

/// Atalhos no fim do painel geral: cada um abre a janela do PulseGlass na ferramenta.
struct ToolsModule: View {
    @Environment(AppActions.self) private var actions
    var body: some View {
        HStack(spacing: 8) {
            tool("Rede", "speedometer", .cyan) { actions.openTool(.network) }
            tool("Lixo", "trash", .gray) { actions.openTool(.trash) }
            tool("Caches", "sparkles", .orange) { actions.openTool(.caches) }
            tool("Disco", "internaldrive", .indigo) { actions.openTool(.overview) }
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
