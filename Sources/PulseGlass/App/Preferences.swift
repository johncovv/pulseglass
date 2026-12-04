import Foundation
import Observation
import PulseCore

@MainActor @Observable
final class Preferences {
    var menuBarMetrics: [Metric] { didSet { save(menuBarMetrics, "menuBarMetrics") } }
    var intervals: Intervals { didSet { save(intervals, "intervals") } }
    var temperatureUnit: TemperatureUnit { didSet { save(temperatureUnit, "temperatureUnit") } }
    var widgets: [WidgetConfig] { didSet { save(widgets, "widgets") } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        menuBarMetrics = Self.load("menuBarMetrics", defaults) ?? [.cpu, .memory, .sensors, .battery]
        intervals = Self.load("intervals", defaults) ?? .default
        temperatureUnit = Self.load("temperatureUnit", defaults) ?? .celsius
        widgets = Self.load("widgets", defaults) ?? []
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }
    private static func load<T: Decodable>(_ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
