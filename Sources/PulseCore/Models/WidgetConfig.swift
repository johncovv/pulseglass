import CoreGraphics
import Foundation

public enum WidgetSize: String, Codable, CaseIterable, Sendable {
    case small, medium, large
    public var size: CGSize {
        switch self {
        case .small: CGSize(width: 170, height: 170)
        case .medium: CGSize(width: 350, height: 170)
        case .large: CGSize(width: 350, height: 360)
        }
    }
    public var maxMetrics: Int { switch self { case .small: 1; case .medium: 3; case .large: Metric.allCases.count } }
    public var title: String { switch self { case .small: "Pequeno"; case .medium: "Médio"; case .large: "Grande" } }
}

public enum WidgetLayer: String, Codable, CaseIterable, Sendable {
    case desktop, floating
    public var title: String { self == .desktop ? "Mesa (atrás das janelas)" : "Flutuante (por cima)" }
}

public struct WidgetConfig: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var size: WidgetSize
    public var layer: WidgetLayer
    public var metrics: [Metric]
    public var screenID: UInt32?
    /// Posição relativa (0...1) dentro da área visível da tela.
    public var relative = CGPoint(x: 1, y: 1)

    public init(size: WidgetSize, layer: WidgetLayer, metrics: [Metric]) {
        self.size = size; self.layer = layer; self.metrics = Array(metrics.prefix(size.maxMetrics))
    }
}

public enum WidgetPlacement {
    public static func relative(origin: CGPoint, size: CGSize, screen: CGRect) -> CGPoint {
        func axis(_ v: CGFloat, _ start: CGFloat, _ free: CGFloat) -> CGFloat { free > 0 ? min(max((v - start) / free, 0), 1) : 0 }
        return CGPoint(x: axis(origin.x, screen.minX, screen.width - size.width),
                       y: axis(origin.y, screen.minY, screen.height - size.height))
    }

    /// Tela salva se ainda existir; senão a primeira (principal).
    public static func origin(relative: CGPoint, size: CGSize, screenID: UInt32?, screens: [(id: UInt32, frame: CGRect)]) -> CGPoint {
        guard let screen = screens.first(where: { $0.id == screenID }) ?? screens.first else { return .zero }
        let f = screen.frame
        return CGPoint(x: f.minX + relative.x * max(f.width - size.width, 0),
                       y: f.minY + relative.y * max(f.height - size.height, 0))
    }
}
