import SwiftUI
import PulseCore

/// Revisão antes de remover: grupos com caixa por item e por grupo, rolagem própria e a escolha de como remover.
struct ReviewSheet: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        @Bindable var model = model
        if let review = model.review {
            VStack(spacing: 0) {
                header(review)
                Divider().overlay(Color.white.opacity(0.08))
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(review.groups, id: \.self) { group in groupView(group, review) }
                    }
                    .padding(14)
                }
                footer(review)
            }
            .frame(width: 660, height: 640)
            .foregroundStyle(.white)
            .background(Palette.rgb(0x252233))
            .environment(\.colorScheme, .dark)
            .overlay { if model.isRemoving { removingOverlay } }
            .interactiveDismissDisabled(model.isRemoving)
            .sheet(isPresented: $model.confirmingDelete) { ConfirmDeleteSheet().environment(model) }
        }
    }

    private func header(_ review: DiskSpaceModel.Review) -> some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Remover \(review.chosen.count) \(review.chosen.count == 1 ? "item" : "itens")").font(.system(size: 20, weight: .bold))
                Text("Desmarque o que quiser manter. Nada sai do disco antes de você confirmar.")
                    .font(.system(size: 13)).foregroundStyle(DiskStyle.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.disk(review.total)).font(.system(size: 24, weight: .bold)).monospacedDigit()
                Text("de \(Format.disk(review.items.reduce(0) { $0 + $1.size })) encontrados").font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary)
            }
        }
        .padding(.horizontal, 26).padding(.top, 22).padding(.bottom, 16)
    }

    private func groupView(_ group: RemovalItem.Group, _ review: DiskSpaceModel.Review) -> some View {
        let items = review.items(in: group)
        let on = items.filter { !review.excluded.contains($0.id) }
        let open = !review.collapsed.contains(group)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { setAll(items, on: on.count != items.count) } label: {
                    CheckBox(state: on.isEmpty ? .off : on.count == items.count ? .on : .mixed)
                }
                .buttonStyle(.plain)
                ToolIcon(symbol: symbol(group), color: group.color, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        Text(group.title).font(.system(size: 13, weight: .semibold))
                        Text("\(on.count) de \(items.count)").font(.system(size: 13)).foregroundStyle(DiskStyle.tertiary)
                        if group.isPersonal {
                            Text("ARQUIVOS PESSOAIS").font(.system(size: 9, weight: .bold)).kerning(0.3)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.yellow.opacity(0.18), in: .rect(cornerRadius: 5)).foregroundStyle(.yellow)
                        }
                    }
                    Text(group.hint).font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary).lineLimit(1)
                }
                Spacer()
                Text(Format.disk(on.reduce(0) { $0 + $1.size })).font(.system(size: 13)).monospacedDigit()
                Button { toggleOpen(group) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .frame(width: 24, height: 24).background(Color.white.opacity(0.08), in: .rect(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .contentShape(.rect)
            .onTapGesture { toggleOpen(group) }
            if open {
                VStack(spacing: 0) {
                    ForEach(items) { item in itemRow(item, checked: !review.excluded.contains(item.id)) }
                }
                .padding(.leading, 40).padding(.trailing, 12).padding(.bottom, 8)
            }
        }
        .background(Color.white.opacity(0.05), in: .rect(cornerRadius: 12))
    }

    private func itemRow(_ item: RemovalItem, checked: Bool) -> some View {
        Button { toggle(item) } label: {
            HStack(spacing: 10) {
                CheckBox(state: checked ? .on : .off, size: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    Text(item.detail.isEmpty ? shortPath(item.url) : item.detail).font(.system(size: 10)).foregroundStyle(DiskStyle.tertiary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                Text(Format.disk(item.size)).font(.system(size: 12)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
            }
            .padding(.horizontal, 8).padding(.vertical, 7)
            .opacity(checked ? 1 : 0.55)
            .contentShape(.rect)
            .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.05)).frame(height: 1) }
        }
        .buttonStyle(.plain)
        .help(item.url.path)
    }

    private func footer(_ review: DiskSpaceModel.Review) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Como remover").font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
                option("Mover para o Lixo", "dá para desfazer", selected: review.how == .trash, tint: Palette.rgb(0x0A84FF)) { setHow(.trash) }
                option("Apagar de vez", "libera na hora", selected: review.how == .delete, tint: Palette.rgb(0xFF453A)) { setHow(.delete) }
            }
            if review.how == .delete && review.personalCount > 0 {
                Label("\(review.personalCount) \(review.personalCount == 1 ? "item é arquivo pessoal" : "itens são arquivos pessoais"). Apagando de vez, eles não passam pelo Lixo e não voltam.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12)).symbolRenderingMode(.multicolor)
                    .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.14), in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.red.opacity(0.35)))
            }
            HStack(spacing: 10) {
                Spacer()
                Button("Cancelar") { model.review = nil }.buttonStyle(GradientButtonStyle(prominent: false)).keyboardShortcut(.cancelAction)
                    .disabled(model.isRemoving)
                if review.how == .trash {
                    Button("Mover \(Format.disk(review.total)) para o Lixo") { model.perform() }
                        .buttonStyle(GradientButtonStyle()).disabled(review.chosen.isEmpty || model.isRemoving)
                } else {
                    Button("Apagar \(Format.disk(review.total)) de vez…") { model.confirmingDelete = true }
                        .buttonStyle(GradientButtonStyle(role: .destructive)).disabled(review.chosen.isEmpty || model.isRemoving)
                }
            }
        }
        .padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 20)
        .background(Color.black.opacity(0.15))
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1) }
    }

    private func option(_ title: String, _ hint: String, selected: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle().strokeBorder(selected ? tint : Color.white.opacity(0.4), lineWidth: selected ? 4.5 : 1.5).frame(width: 15, height: 15)
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(hint).font(.system(size: 12)).foregroundStyle(DiskStyle.tertiary)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(selected ? tint.opacity(0.14) : .clear, in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? tint : Color.white.opacity(0.12), lineWidth: selected ? 1.5 : 1))
            .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private var removingOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
            LabeledProgress(value: Double(model.removedCount) / Double(max(model.removalTotal, 1)),
                            status: "\(model.review?.how == .delete ? "Apagando" : "Movendo para o Lixo") \(model.removedCount) de \(model.removalTotal)")
                .frame(width: 340).padding(24).background(Palette.rgb(0x2A2738), in: .rect(cornerRadius: 14))
        }
    }

    private func symbol(_ group: RemovalItem.Group) -> String {
        model.recommendations.first { $0.group == group }?.symbol ?? (group == .marked ? "folder" : "doc")
    }

    private func shortPath(_ url: URL) -> String {
        let home = model.homeURL.path
        return url.path.hasPrefix(home) ? "~" + url.path.dropFirst(home.count) : url.path
    }

    private func toggle(_ item: RemovalItem) {
        if model.review?.excluded.contains(item.id) == true { model.review?.excluded.remove(item.id) } else { model.review?.excluded.insert(item.id) }
    }

    private func setAll(_ items: [RemovalItem], on: Bool) {
        for item in items { if on { model.review?.excluded.remove(item.id) } else { model.review?.excluded.insert(item.id) } }
    }

    private func toggleOpen(_ group: RemovalItem.Group) {
        if model.review?.collapsed.contains(group) == true { model.review?.collapsed.remove(group) } else { model.review?.collapsed.insert(group) }
    }

    private func setHow(_ how: DiskSpaceModel.How) { model.review?.how = how }
}

/// Segunda confirmação para apagar de vez: o botão só libera depois de marcar que entendeu.
struct ConfirmDeleteSheet: View {
    @Environment(DiskSpaceModel.self) private var model
    @State private var understood = false

    var body: some View {
        let review = model.review
        let count = review?.chosen.count ?? 0
        VStack(spacing: 14) {
            Image(systemName: "trash.fill").font(.system(size: 26)).foregroundStyle(Palette.rgb(0xFF453A))
                .frame(width: 60, height: 60).background(Color.red.opacity(0.18), in: .circle)
            Text("Apagar \(count) \(count == 1 ? "item" : "itens") de vez?").font(.system(size: 17, weight: .bold))
            Text(message(review)).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { understood.toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: understood ? "checkmark.square.fill" : "square").font(.system(size: 16))
                        .foregroundStyle(understood ? Palette.rgb(0xFF453A) : .white.opacity(0.5))
                    Text("Entendo que não dá para desfazer").font(.system(size: 13))
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 10))
                .contentShape(.rect(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                Button { model.confirmingDelete = false } label: { Text("Cancelar").frame(maxWidth: .infinity) }
                    .buttonStyle(GradientButtonStyle()).keyboardShortcut(.defaultAction)
                Button { model.perform() } label: { Text("Apagar de vez").frame(maxWidth: .infinity) }
                    .buttonStyle(GradientButtonStyle(role: understood ? .destructive : nil, prominent: understood))
                    .disabled(!understood || model.isRemoving)
                    .opacity(understood ? 1 : 0.5)
            }
            Text("Cancelar é o botão padrão: Enter não apaga nada.").font(.system(size: 11)).foregroundStyle(DiskStyle.tertiary)
        }
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 20)
        .frame(width: 380)
        .foregroundStyle(.white)
        .background(Palette.rgb(0x2A2738))
        .environment(\.colorScheme, .dark)
    }

    private func message(_ review: DiskSpaceModel.Review?) -> String {
        guard let review else { return "" }
        var text = "\(Format.disk(review.total)) serão apagados sem passar pelo Lixo"
        if review.personalCount > 0 { text += ", incluindo \(review.personalCount) \(review.personalCount == 1 ? "arquivo pessoal" : "arquivos e pastas pessoais")" }
        return text + ". Isso não pode ser desfeito."
    }
}

struct CheckBox: View {
    enum State { case on, off, mixed }
    var state: State
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28)
                .fill(state == .off ? Color.clear : Palette.rgb(0x0A84FF))
                .overlay(RoundedRectangle(cornerRadius: size * 0.28).strokeBorder(state == .off ? Color.white.opacity(0.35) : Palette.rgb(0x0A84FF), lineWidth: 1.5))
            switch state {
            case .on: Image(systemName: "checkmark").font(.system(size: size * 0.55, weight: .heavy)).foregroundStyle(.white)
            case .mixed: Capsule().fill(.white).frame(width: size * 0.45, height: 2)
            case .off: EmptyView()
            }
        }
        .frame(width: size, height: size)
    }
}
