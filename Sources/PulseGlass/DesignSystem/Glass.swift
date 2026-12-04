import SwiftUI
import PulseCore

extension Level {
    var color: Color {
        switch self { case .normal: .primary; case .warning: .orange; case .critical: .red }
    }
    var tint: Color {
        switch self { case .normal: .accentColor; case .warning: .orange; case .critical: .red }
    }
}

/// Cartão Liquid Glass padrão do app.
struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 22
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }
}

/// Linha + preenchimento em Canvas (mais leve que Swift Charts para 60 pontos/s).
struct Sparkline: View {
    var values: [Double]
    var range: ClosedRange<Double>? = 0...1
    var tint: Color = .accentColor

    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let lo = range?.lowerBound ?? (values.min() ?? 0)
            let hi = max(range?.upperBound ?? (values.max() ?? 1), lo + .ulpOfOne)
            let step = size.width / CGFloat(values.count - 1)
            var line = Path()
            for (i, v) in values.enumerated() {
                let y = size.height * (1 - CGFloat((min(max(v, lo), hi) - lo) / (hi - lo)))
                let p = CGPoint(x: CGFloat(i) * step, y: y)
                i == 0 ? line.move(to: p) : line.addLine(to: p)
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            ctx.fill(fill, with: .linearGradient(Gradient(colors: [tint.opacity(0.35), tint.opacity(0)]),
                                                  startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Sparkline que observa só a própria série.
struct HistorySparkline: View {
    let history: History
    var range: ClosedRange<Double>? = 0...1
    var tint: Color = .accentColor
    var body: some View { Sparkline(values: history.values, range: range, tint: tint) }
}

struct MetricRow: View {
    var title: String
    var value: String
    var level: Level = .normal
    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit().fontWeight(.medium).foregroundStyle(level.color)
        }
        .font(.callout)
    }
}

struct UsageBar: View {
    var fraction: Double
    var tint: Color = .accentColor
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(tint).frame(width: g.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 6)
    }
}
