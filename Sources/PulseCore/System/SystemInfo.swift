/// Capacidades de hardware que variam entre modelos de Mac (lidas uma vez).
public enum SystemInfo {
    /// Mac mini, Studio, iMac e Pro não têm bateria: a seção e os itens de bateria somem.
    public static let hasBattery = !IORegistry.values(forKey: "CycleCount", matching: "AppleSmartBattery").isEmpty
}
