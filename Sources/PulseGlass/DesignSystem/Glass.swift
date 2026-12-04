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

/// Paleta do brilho da Siri (iOS/macOS 27): laranja → rosa → roxo → azul → ciano.
enum SiriPalette {
    static let colors: [Color] = [
        Color(red: 1.00, green: 0.55, blue: 0.20), Color(red: 1.00, green: 0.28, blue: 0.55),
        Color(red: 0.62, green: 0.32, blue: 1.00), Color(red: 0.20, green: 0.50, blue: 1.00),
        Color(red: 0.25, green: 0.85, blue: 1.00), Color(red: 1.00, green: 0.55, blue: 0.20),
    ]
}

/// Cartão em vidro escuro: o tint preto impede que o vidro assuma a cor do que está atrás.
struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 22
    var glow = false
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassEffect(.regular.tint(.black.opacity(0.45)), in: .rect(cornerRadius: cornerRadius))
            .overlay { if glow { SiriGlow(cornerRadius: cornerRadius) } }
    }
}

/// Contorno luminoso multicolorido que gira devagar (só roda enquanto está na tela).
struct SiriGlow: View {
    var cornerRadius: CGFloat
    @State private var angle = 0.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        let gradient = Rectangle()
            .fill(AngularGradient(colors: SiriPalette.colors, center: .center))
            .scaleEffect(2)
            .rotationEffect(.degrees(angle))
        ZStack {
            gradient.mask(shape.stroke(lineWidth: 10)).blur(radius: 14)
            gradient.mask(shape.stroke(lineWidth: 4)).blur(radius: 4)
            gradient.mask(shape.strokeBorder(lineWidth: 1.5))
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .onAppear { withAnimation(.linear(duration: 10).repeatForever(autoreverses: false)) { angle = 360 } }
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
