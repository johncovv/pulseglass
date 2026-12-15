/// Capacidades de hardware que variam entre modelos de Mac (lidas uma vez).
public enum SystemInfo {
    /// Mac mini, Studio, iMac e Pro não têm bateria: a seção e os itens de bateria somem.
    public static let hasBattery = !IORegistry.values(forKey: "CycleCount", matching: "AppleSmartBattery").isEmpty

    /// MacBook Air não tem ventoinha: esquenta mais por projeto e a linha de ventoinhas some.
    public static let hasFans = (SMCClient()?.read("FNum") ?? 0) > 0

    /// Geração do chip ("Apple M3 Pro" → 3). Chip desconhecido conta como o mais novo.
    public static let chipGeneration = chipGeneration(brand: Sysctl.string("machdep.cpu.brand_string") ?? "")

    public static func chipGeneration(brand: String) -> Int {
        guard let range = brand.range(of: "Apple M") else { return .max }
        return Int(brand[range.upperBound...].prefix { $0.isNumber }) ?? .max
    }
}
