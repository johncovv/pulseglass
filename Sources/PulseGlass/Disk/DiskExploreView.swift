import SwiftUI
import PulseCore

/// Mapa de bolhas: cada bolha é uma pasta ou arquivo, com área proporcional ao tamanho.
struct BubbleMap: View {
    var nodes: [DiskNode]
    var color: (DiskNode) -> Color
    var name: (DiskNode) -> String
    var isSelected: (DiskNode) -> Bool
    var canSelect: (DiskNode) -> Bool
    var onTap: (DiskNode) -> Void

    static let limit = 24

    var body: some View {
        GeometryReader { geo in
            let shown = Array(nodes.prefix(Self.limit))
            let rects = BubbleLayout.pack(shown.map { Double($0.size) }, in: geo.size)
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(shown, rects)), id: \.0.id) { node, rect in
                    bubble(node, diameter: rect.width)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
        }
    }

    private func bubble(_ node: DiskNode, diameter d: CGFloat) -> some View {
        let tint = color(node)
        let selected = isSelected(node)
        return Button { onTap(node) } label: {
            ZStack {
                Circle().fill(RadialGradient(colors: [tint.opacity(selected ? 0.8 : 0.58), tint.opacity(selected ? 0.38 : 0.16)],
                                             center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: d * 0.72))
                Circle().strokeBorder(selected ? Color.white : tint.opacity(0.7), lineWidth: selected ? 3 : 1)
                VStack(spacing: 2) {
                    if d >= 64 {
                        Text(name(node)).font(.system(size: max(11, min(22, d / 11)), weight: .bold)).lineLimit(1)
                            .minimumScaleFactor(0.7).truncationMode(.middle)
                    }
                    if d >= 58 {
                        Text(Format.disk(node.size)).font(.system(size: max(10, min(17, d / 15)), weight: .medium)).monospacedDigit()
                            .opacity(0.85).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .padding(.horizontal, d * 0.12)
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(Palette.rgb(0x0A84FF), in: .circle)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        .position(x: d * 0.85, y: d * 0.15)
                }
            }
            .frame(width: d, height: d)
            .shadow(color: selected ? Palette.rgb(0x0A84FF).opacity(0.5) : .black.opacity(0.25), radius: selected ? 12 : 10, y: 6)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(name(node) + (canSelect(node) ? "" : " · só leitura"))
    }
}

struct DiskExploreView: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                breadcrumb
                Spacer()
                Picker("Modo", selection: $model.mode) {
                    Text("Navegar").tag(DiskSpaceModel.Mode.navigate)
                    Text("Selecionar").tag(DiskSpaceModel.Mode.select)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
            }
            .padding(.horizontal, 22).padding(.bottom, 12)
            if let node = model.currentNode {
                HStack(spacing: 18) {
                    list(node).frame(width: 330)
                    ZStack(alignment: .bottomLeading) {
                        BubbleMap(nodes: node.children, color: model.color(for:), name: model.displayName, isSelected: model.isSelected,
                                  canSelect: model.canSelect, onTap: tap)
                            .padding(16)
                            .animation(.smooth, value: node.path)
                        Text(model.mode == .select ? "Selecionar: clique nas bolhas para marcar. Use › na lista para entrar numa pasta."
                                                   : "Navegar: clique numa bolha para entrar na pasta.")
                            .font(.system(size: 12)).foregroundStyle(DiskStyle.tertiary).padding(16)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RadialGradient(colors: [Color.white.opacity(0.06), Color.white.opacity(0.015)], center: .center, startRadius: 0, endRadius: 420),
                                in: .rect(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.08)))
                }
                .padding(.horizontal, 22).padding(.bottom, 16)
            }
            SelectionTray()
        }
    }

    private func tap(_ node: DiskNode) {
        if model.mode == .select, model.canSelect(node) { model.toggle(node) } else { model.open(node) }
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.path.enumerated()), id: \.offset) { depth, path in
                if depth > 0 { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(DiskStyle.tertiary) }
                let isLast = depth == model.path.count - 1
                Button { model.goTo(depth: depth) } label: {
                    Text(model.home?.node(at: path).map(model.displayName) ?? "")
                        .font(.system(size: 13, weight: isLast ? .semibold : .regular))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(isLast ? Color.white.opacity(0.14) : .clear, in: .rect(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func list(_ node: DiskNode) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.displayName(node)).font(.system(size: 22, weight: .bold)).lineLimit(1)
                Text("\(Format.disk(node.size)) · \(node.children.count) \(node.children.count == 1 ? "item grande" : "itens grandes")")
                    .font(.system(size: 12)).foregroundStyle(DiskStyle.secondary)
            }
            .padding(18)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(node.children) { child in row(child, parentSize: node.size) }
                    if node.otherSize > 0 {
                        HStack {
                            Text("Arquivos menores").foregroundStyle(DiskStyle.secondary)
                            Spacer()
                            Text(Format.disk(node.otherSize)).foregroundStyle(DiskStyle.secondary).monospacedDigit()
                        }
                        .font(.system(size: 12)).padding(.horizontal, 12).padding(.vertical, 9)
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 10)
            }
        }
        .glassCard(radius: 18)
    }

    private func row(_ node: DiskNode, parentSize: Int64) -> some View {
        let selected = model.isSelected(node)
        let selectable = model.canSelect(node)
        let canOpen = node.isDirectory && !node.children.isEmpty
        return HStack(spacing: 10) {
            if model.mode == .select {
                Button { model.toggle(node) } label: {
                    Image(systemName: selectable ? (selected ? "checkmark.circle.fill" : "circle") : "lock.fill")
                        .font(.system(size: selectable ? 16 : 11))
                        .foregroundStyle(selected ? Palette.rgb(0x0A84FF) : DiskStyle.tertiary)
                        .frame(width: 18)
                }
                .buttonStyle(.plain).disabled(!selectable)
                .help(selectable ? "" : "Só leitura: entre na pasta para escolher o que remover")
            }
            Circle().fill(model.color(for: node)).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.displayName(node) + (node.unreadable ? " · sem permissão" : "")).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                GeometryReader { g in
                    Capsule().fill(Color.white.opacity(0.08))
                        .overlay(alignment: .leading) {
                            Capsule().fill(model.color(for: node))
                                .frame(width: max(3, g.size.width * Double(node.size) / Double(max(parentSize, 1))))
                        }
                }
                .frame(height: 3)
            }
            Text(Format.disk(node.size)).font(.system(size: 12)).monospacedDigit().foregroundStyle(DiskStyle.secondary)
                .frame(width: 72, alignment: .trailing)
            if canOpen {
                Button { model.open(node) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22).background(Color.white.opacity(0.1), in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(width: 22, height: 22)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(selected ? Palette.rgb(0x0A84FF).opacity(0.22) : .clear, in: .rect(cornerRadius: 10))
        .contentShape(.rect)
        .onTapGesture { tap(node) }
    }
}

/// Barra de baixo: tudo o que foi marcado, de qualquer pasta.
struct SelectionTray: View {
    @Environment(DiskSpaceModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.selection.isEmpty ? "Nada selecionado"
                     : "\(model.selection.count) \(model.selection.count == 1 ? "item selecionado" : "itens selecionados")")
                    .font(.system(size: 13, weight: .semibold))
                Text(model.selection.isEmpty ? "Marque pastas para remover" : "\(Format.disk(model.selectionBytes)) no total")
                    .font(.system(size: 12)).foregroundStyle(DiskStyle.secondary).monospacedDigit()
            }
            .frame(width: 170, alignment: .leading)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(model.selection) { item in
                        HStack(spacing: 6) {
                            Text(item.detail).foregroundStyle(DiskStyle.tertiary).lineLimit(1).truncationMode(.head)
                            Text(item.name).lineLimit(1)
                            Text(Format.disk(item.size)).foregroundStyle(DiskStyle.secondary).monospacedDigit()
                            Button { model.deselect(item) } label: {
                                Image(systemName: "xmark").font(.system(size: 8, weight: .heavy))
                                    .frame(width: 18, height: 18).background(Color.white.opacity(0.14), in: .circle)
                            }
                            .buttonStyle(.plain)
                        }
                        .font(.system(size: 12))
                        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 5)
                        .background(Color.white.opacity(0.1), in: .capsule)
                    }
                }
            }
            .scrollIndicators(.never)
            Button("Limpar seleção") { model.clearSelection() }
                .buttonStyle(GradientButtonStyle(prominent: false)).disabled(model.selection.isEmpty)
            Button("Revisar e remover…") { model.reviewSelection() }
                .buttonStyle(GradientButtonStyle()).disabled(model.selection.isEmpty)
                .opacity(model.selection.isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 22).padding(.vertical, 14)
        .background(Color.black.opacity(0.28))
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1) }
    }
}
