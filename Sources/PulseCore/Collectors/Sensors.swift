public enum SensorClassifier {
    /// Tabela de prefixos de chaves SMC por geração do Apple Silicon. Ajuste aqui ao suportar outro chip.
    /// M1/M2/M4: Tp/Te = CPU, Tg = GPU. M3: Tf0x/Tf4x = CPU, Tf1x/Tf2x = GPU. M5: também Ts0x = CPU.
    public static func group(for key: String, generation: Int = SystemInfo.chipGeneration) -> SensorGroup? {
        let k = Array(key)
        guard k.count == 4, k[0] == "T" else { return nil }
        switch (k[1], k[2]) {
        case ("p", _), ("e", _): return .cpu
        case ("f", "0"), ("f", "4"): return generation == 3 ? .cpu : nil
        case ("f", "1"), ("f", "2"): return generation == 3 ? .gpu : nil
        // Ts..P é o apoio de pulso; antes do M5, Ts.. são sensores de superfície, não da CPU.
        case ("s", let c) where c.isNumber && k[3] != "P": return generation >= 5 ? .cpu : nil
        case ("g", _): return .gpu
        case ("m", _): return .soc
        case ("H", _): return .ssd
        case ("B", _) where k[3] == "T": return .battery
        default: return nil
        }
    }

    public static let validRange: Range<Double> = 1..<130

    public static func aggregate(_ values: [SensorGroup: [Double]]) -> [SensorGroup: GroupTemperature] {
        values.reduce(into: [:]) { result, entry in
            let valid = entry.value.filter(validRange.contains)
            guard let max = valid.max() else { return }
            result[entry.key] = GroupTemperature(average: valid.reduce(0, +) / Double(valid.count), maximum: max)
        }
    }
}

public struct SensorCollector: Collector {
    /// Máximo de chaves lidas por grupo a cada amostra (o M5 Pro tem ~45 de GPU quase idênticas).
    static let keysPerGroup = 8

    private let smc = SMCClient()
    private var plan: [SensorGroup: [String]]?
    private var fanCount = 0

    public init() {}

    public mutating func sample(at now: ContinuousClock.Instant) -> SensorReading? {
        guard let smc else { return nil }
        if plan == nil { discover(smc) }
        let values = (plan ?? [:]).mapValues { $0.compactMap(smc.read) }
        let fans = (0..<fanCount).compactMap { i -> FanReading? in
            guard let rpm = smc.read("F\(i)Ac") else { return nil }
            return FanReading(rpm: rpm, minRPM: smc.read("F\(i)Mn") ?? 0, maxRPM: smc.read("F\(i)Mx") ?? 0)
        }
        return SensorReading(groups: SensorClassifier.aggregate(values), fans: fans)
    }

    private mutating func discover(_ smc: SMCClient) {
        var found: [SensorGroup: [String]] = [:]
        for key in smc.keys() {
            guard let group = SensorClassifier.group(for: key), smc.type(of: key) == "flt ",
                  let value = smc.read(key), SensorClassifier.validRange.contains(value) else { continue }
            found[group, default: []].append(key)
        }
        plan = found.mapValues { keys in
            guard keys.count > Self.keysPerGroup else { return keys }
            let step = Double(keys.count) / Double(Self.keysPerGroup)
            return (0..<Self.keysPerGroup).map { keys[Int(Double($0) * step)] }
        }
        fanCount = Int(smc.read("FNum") ?? 0)
    }
}
