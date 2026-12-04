// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PulseGlass",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PulseCore", linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(name: "PulseGlass", dependencies: ["PulseCore"]),
        .testTarget(name: "PulseCoreTests", dependencies: ["PulseCore"]),
    ]
)
