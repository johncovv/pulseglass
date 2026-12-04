import IOKit
import os

/// Espelho de `SMCKeyData_t` do AppleSMC (80 bytes; o padding é explícito porque tuplas Swift não preenchem o fim).
struct SMCKeyData {
    var key: UInt32 = 0
    var vers: (UInt8, UInt8, UInt8, UInt8, UInt16) = (0, 0, 0, 0, 0)
    var pLimit: (UInt16, UInt16, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0)
    var dataSize: UInt32 = 0
    var dataType: UInt32 = 0
    var dataAttributes: UInt8 = 0
    var padding: (UInt8, UInt8, UInt8) = (0, 0, 0)
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)
        = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
}

public enum SMCDecoding {
    public static func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
    public static func string(_ v: UInt32) -> String {
        String(decoding: [UInt8(v >> 24 & 0xff), UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff)], as: UTF8.self)
    }

    public static func decode(type: String, bytes b: [UInt8]) -> Double? {
        switch type {
        case "flt " where b.count >= 4:
            return Double(Float(bitPattern: UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24))
        case "ui8 " where b.count >= 1: return Double(b[0])
        case "ui16" where b.count >= 2: return Double(UInt16(b[0]) << 8 | UInt16(b[1]))
        case "ui32" where b.count >= 4:
            return Double(UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3]))
        case "sp78" where b.count >= 2: return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1]))) / 256
        case "fpe2" where b.count >= 2: return Double(UInt16(b[0]) << 8 | UInt16(b[1])) / 4
        default: return nil
        }
    }
}

/// Conexão com o AppleSMC. Guarda em cache o tipo/tamanho de cada chave para ler com uma chamada só.
public final class SMCClient {
    private static let log = Logger(subsystem: "dev.pulseglass", category: "SMC")
    private var connection: io_connect_t = 0
    private var info: [UInt32: (size: UInt32, type: String)] = [:]

    public init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else {
            Self.log.error("IOServiceOpen(AppleSMC) falhou")
            return nil
        }
    }

    deinit { IOServiceClose(connection) }

    public func keys() -> [String] {
        guard let count = read("#KEY").map(Int.init), count > 0 else { return [] }
        return (0..<count).compactMap { index in
            var input = SMCKeyData()
            input.data8 = 8                       // kSMCGetKeyFromIndex
            input.data32 = UInt32(index)
            return call(&input) ? SMCDecoding.string(input.key) : nil
        }
    }

    public func type(of key: String) -> String? { keyInfo(SMCDecoding.fourCC(key))?.type }

    public func read(_ key: String) -> Double? {
        let code = SMCDecoding.fourCC(key)
        guard let meta = keyInfo(code) else { return nil }
        var input = SMCKeyData()
        input.key = code
        input.dataSize = meta.size
        input.data8 = 5                           // kSMCReadKey
        guard call(&input) else { return nil }
        let bytes = withUnsafeBytes(of: input.bytes) { Array($0.prefix(Int(meta.size))) }
        return SMCDecoding.decode(type: meta.type, bytes: bytes)
    }

    private func keyInfo(_ code: UInt32) -> (size: UInt32, type: String)? {
        if let cached = info[code] { return cached }
        var input = SMCKeyData()
        input.key = code
        input.data8 = 9                           // kSMCGetKeyInfo
        guard call(&input) else { return nil }
        let meta = (size: input.dataSize, type: SMCDecoding.string(input.dataType))
        info[code] = meta
        return meta
    }

    private func call(_ data: inout SMCKeyData) -> Bool {
        var output = SMCKeyData()
        var size = MemoryLayout<SMCKeyData>.stride
        let kr = IOConnectCallStructMethod(connection, 2, &data, MemoryLayout<SMCKeyData>.stride, &output, &size)
        data = output
        return kr == KERN_SUCCESS && output.result == 0
    }
}
