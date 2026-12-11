import CoreGraphics
import Foundation

/// Posiciona bolhas com área proporcional ao valor, sem sobreposição, o mais juntas possível no retângulo.
/// Gulosa: a maior no centro e cada próxima encostada numa já posta, no ponto livre mais central.
/// Feita para poucas dezenas de bolhas (o mapa mostra no máximo ~30 por pasta).
public enum BubbleLayout {
    public static func pack(_ values: [Double], in size: CGSize, gap: Double = 8) -> [CGRect] {
        guard !values.isEmpty, size.width > 0, size.height > 0 else { return values.map { _ in .zero } }
        let biggest = max(values.max() ?? 1, 1e-9)
        let radii = values.map { sqrt(max($0, biggest * 0.0004)) }
        let aspect = size.width / size.height
        var placed: [(x: Double, y: Double, r: Double)] = []
        for r in radii {
            guard !placed.isEmpty else { placed.append((0, 0, r)); continue }
            var best: (score: Double, x: Double, y: Double)?
            for p in placed {
                let d = p.r + r + 0.15
                for step in 0..<120 {
                    let angle = Double(step) * .pi / 60
                    let x = p.x + d * cos(angle), y = p.y + d * sin(angle)
                    guard placed.allSatisfy({ hypot(x - $0.x, y - $0.y) >= $0.r + r + 0.15 - 1e-6 }) else { continue }
                    let score = max(abs(x) + r * aspect, (abs(y) + r) * aspect) + 0.3 * hypot(x / aspect, y)
                    if best == nil || score < best!.score { best = (score, x, y) }
                }
            }
            if let best { placed.append((best.x, best.y, r)) }
        }
        let minX = placed.map { $0.x - $0.r }.min()!, maxX = placed.map { $0.x + $0.r }.max()!
        let minY = placed.map { $0.y - $0.r }.min()!, maxY = placed.map { $0.y + $0.r }.max()!
        let margin = gap * 1.5
        let scale = min((size.width - 2 * margin) / max(maxX - minX, 1e-9), (size.height - 2 * margin) / max(maxY - minY, 1e-9))
        let offsetX = (size.width - (maxX - minX) * scale) / 2, offsetY = (size.height - (maxY - minY) * scale) / 2
        return placed.map { p in
            let radius = max(p.r * scale - gap / 2, 2)
            let cx = (p.x - minX) * scale + offsetX, cy = (p.y - minY) * scale + offsetY
            return CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
        }
    }
}
