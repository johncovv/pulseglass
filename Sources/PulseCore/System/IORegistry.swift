import IOKit
import Foundation

public enum IORegistry {
    /// Todas as propriedades de cada serviço da classe.
    public static func properties(matching className: String) -> [[String: Any]] {
        services(className) { service in
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return nil }
            return props?.takeRetainedValue() as? [String: Any]
        }
    }

    /// Só uma propriedade de cada serviço (bem mais barato que `properties`).
    public static func values(forKey key: String, matching className: String) -> [Any] {
        services(className) { service in
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
    }

    /// Os serviços da classe, retidos: quem recebe libera com `IOObjectRelease`.
    public static func entries(matching className: String) -> [io_object_t] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var result: [io_object_t] = []
        while case let service = IOIteratorNext(iterator), service != 0 { result.append(service) }
        return result
    }

    private static func services<T>(_ className: String, _ body: (io_object_t) -> T?) -> [T] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var result: [T] = []
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            if let value = body(service) { result.append(value) }
            IOObjectRelease(service)
        }
        return result
    }
}
