import Testing
@testable import PulseCore

struct SystemInfoTests {
    @Test func detectsBatteryOnThisMacBook() {
        // Esta máquina de desenvolvimento é um MacBook; num Mac mini o esperado é false.
        #expect(SystemInfo.hasBattery == !IORegistry.properties(matching: "AppleSmartBattery").isEmpty)
        #expect(SystemInfo.hasBattery)
    }
}
