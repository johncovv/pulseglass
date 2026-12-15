import Testing
@testable import PulseCore

struct SystemInfoTests {
    @Test func detectsBattery() {
        #expect(SystemInfo.hasBattery == !IORegistry.properties(matching: "AppleSmartBattery").isEmpty)
    }
}
