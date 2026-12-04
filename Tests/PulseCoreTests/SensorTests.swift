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
        #expect(SensorClassifier.group(for: "Tp0C") == .cpu)
        #expect(SensorClassifier.group(for: "Te05") == .cpu)
        #expect(SensorClassifier.group(for: "Ts0G") == .cpu)
        #expect(SensorClassifier.group(for: "Ts0P") == nil)     // apoio de pulso
        #expect(SensorClassifier.group(for: "Tg1I") == .gpu)
        #expect(SensorClassifier.group(for: "TG0B") == nil)
        #expect(SensorClassifier.group(for: "Tm0y") == .soc)
        #expect(SensorClassifier.group(for: "TH0a") == .ssd)
        #expect(SensorClassifier.group(for: "TB1T") == .battery)
        #expect(SensorClassifier.group(for: "TaLP") == nil)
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
