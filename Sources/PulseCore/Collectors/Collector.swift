public protocol Collector {
    associatedtype Reading: Sendable & Equatable
    /// `nil` = ainda sem dados (1ª amostra de um delta) ou fonte indisponível.
    mutating func sample(at now: ContinuousClock.Instant) -> Reading?
}

public enum RateMath {
    /// Taxa por segundo entre dois contadores; `nil` se o contador voltou (reset) ou o intervalo é inválido.
    public static func rate(previous: UInt64, current: UInt64, seconds: Double) -> Double? {
        guard seconds > 0, current >= previous else { return nil }
        return Double(current - previous) / seconds
    }
}
