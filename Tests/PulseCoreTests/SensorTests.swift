import Testing
@testable import PulseCore

struct SensorClassifierTests {
    @Test func layoutIs80Bytes() { #expect(MemoryLayout<SMCKeyData>.size == 80) }

    @Test func decodesFloatLittleEndian() {
        let bytes = withUnsafeBytes(of: Float(46.25).bitPattern.littleEndian, Array.init)
        #expect(SMCDecoding.decode(type: "flt ", bytes: bytes) == 46.25)
    }
    @Test func decodesIntegers() {
        #expect(SMCDecoding.decode(type: "ui8 ", bytes: [2]) == 2)
        #expect(SMCDecoding.decode(type: "ui16", bytes: [0x25, 0x80]) == 9600)
        #expect(SMCDecoding.decode(type: "sp78", bytes: [0x30, 0x80]) == 48.5)
        #expect(SMCDecoding.decode(type: "ioft", bytes: [1, 2, 3]) == nil)
    }
    @Test func classifiesM5ProKeys() {
        #expect(SensorClassifier.group(for: "Tp0C", generation: 5) == .cpu)
        #expect(SensorClassifier.group(for: "Te05", generation: 5) == .cpu)
        #expect(SensorClassifier.group(for: "Ts0G", generation: 5) == .cpu)
        #expect(SensorClassifier.group(for: "Ts0P", generation: 5) == nil)     // apoio de pulso
        #expect(SensorClassifier.group(for: "Tg1I", generation: 5) == .gpu)
        #expect(SensorClassifier.group(for: "TfC0", generation: 5) == nil)
        #expect(SensorClassifier.group(for: "TG0B", generation: 5) == nil)
        #expect(SensorClassifier.group(for: "Tm0y", generation: 5) == .soc)
        #expect(SensorClassifier.group(for: "TH0a", generation: 5) == .ssd)
        #expect(SensorClassifier.group(for: "TB1T", generation: 5) == .battery)
        #expect(SensorClassifier.group(for: "TaLP", generation: 5) == nil)
    }
    @Test func classifiesOlderChips() {
        // M1/M2: Tp = CPU, Tg = GPU
        #expect(SensorClassifier.group(for: "Tp09", generation: 1) == .cpu)
        #expect(SensorClassifier.group(for: "Tp1h", generation: 2) == .cpu)
        #expect(SensorClassifier.group(for: "Tg0f", generation: 2) == .gpu)
        // M3: núcleos de desempenho e GPU em Tf
        #expect(SensorClassifier.group(for: "Te05", generation: 3) == .cpu)
        #expect(SensorClassifier.group(for: "Tf04", generation: 3) == .cpu)
        #expect(SensorClassifier.group(for: "Tf4E", generation: 3) == .cpu)
        #expect(SensorClassifier.group(for: "Tf14", generation: 3) == .gpu)
        #expect(SensorClassifier.group(for: "Tf2A", generation: 3) == .gpu)
        // Antes do M5, Ts.. é superfície do notebook, não CPU
        #expect(SensorClassifier.group(for: "Ts0S", generation: 4) == nil)
    }
    @Test func chipGenerationFromBrand() {
        #expect(SystemInfo.chipGeneration(brand: "Apple M1") == 1)
        #expect(SystemInfo.chipGeneration(brand: "Apple M3 Pro") == 3)
        #expect(SystemInfo.chipGeneration(brand: "Apple M12 Max") == 12)
        #expect(SystemInfo.chipGeneration(brand: "Intel(R) Core(TM) i9") == .max)
    }
    @Test func discardsOutOfRange() {
        let groups = SensorClassifier.aggregate([.cpu: [50, 60, -306783232, 0, 200], .gpu: [0]])
        #expect(groups[.cpu] == GroupTemperature(average: 55, maximum: 60))
        #expect(groups[.gpu] == nil)
    }
    @Test(.enabled(if: SMCClient() != nil)) func liveSensors() {
        var c = SensorCollector()
        let r = c.sample(at: ContinuousClock().now)
        #expect(r?.groups[.cpu] != nil)
    }
}
