import Testing
@testable import PulseCore

struct SysctlTests {
    @Test func readsMemSize() {
        #expect((Sysctl.value("hw.memsize", UInt64.self) ?? 0) > 1 << 30)
    }
    @Test func readsString() {
        #expect(Sysctl.string("kern.ostype") == "Darwin")
    }
    @Test func unknownNameIsNil() {
        #expect(Sysctl.value("pulseglass.nope", Int32.self) == nil)
    }
}
