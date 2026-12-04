/// O que pode aparecer na menu bar. Quase sempre é uma métrica; "ciclos" é um recorte da bateria.
/// Os rawValues das métricas são os mesmos de `Metric`, para manter preferências já salvas.
public enum BarItem: String, CaseIterable, Codable, Sendable, Identifiable {
    case cpu, gpu, memory, sensors, battery, cycles, disk, network
    public var id: String { rawValue }

    /// Domínio de coleta que alimenta o item.
    public var metric: Metric {
        self == .cycles ? .battery : Metric(rawValue: rawValue)!
    }

    public var title: String { self == .cycles ? "Ciclos da bateria" : metric.title }
}
