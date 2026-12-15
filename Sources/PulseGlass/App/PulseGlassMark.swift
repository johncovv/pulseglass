import SwiftUI

/// A marca do PulseGlass sem a placa, na cor do `foregroundStyle`.
/// Mesma geometria de assets/pulseglass-mark.svg (espaço 1024, recorte 184…840).
struct PulseGlassMark: View {
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 656
            ctx.translateBy(x: (size.width - 656 * s) / 2 - 184 * s, y: (size.height - 656 * s) / 2 - 184 * s)
            ctx.scaleBy(x: s, y: s)
            let edge = StrokeStyle(lineWidth: 34, lineJoin: .round)
            ctx.drawLayer { layer in
                layer.stroke(Self.plane(top: 400), with: .foreground, style: edge)
                layer.drawLayer { glass in
                    glass.opacity = 0.7
                    glass.fill(Self.plane(top: 255), with: .foreground)
                }
                layer.stroke(Self.plane(top: 255), with: .foreground, style: edge)
                // O pulso é vazado nas duas camadas.
                layer.blendMode = .destinationOut
                layer.stroke(Self.pulse, with: .color(.black), style: StrokeStyle(lineWidth: 40, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }

    /// Losango isométrico de 560 × 350 com o vértice de cima em `top`.
    private static func plane(top: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 512, y: top))
            p.addLine(to: CGPoint(x: 792, y: top + 175))
            p.addLine(to: CGPoint(x: 512, y: top + 350))
            p.addLine(to: CGPoint(x: 232, y: top + 175))
            p.closeSubpath()
        }
    }

    private static let pulse = Path { p in
        p.move(to: CGPoint(x: 330, y: 430))
        for (x, y) in [(430, 430), (470, 345), (530, 520), (570, 430), (694, 430)] as [(CGFloat, CGFloat)] {
            p.addLine(to: CGPoint(x: x, y: y))
        }
    }
}
