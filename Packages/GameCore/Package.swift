// swift-tools-version: 6.0
import PackageDescription

// The rules and sounds of the game in plain Swift: no graphics and no Apple frameworks,
// so it builds and tests on a Mac or on Linux.

// Debug builds are still played on, so the parts that run every frame stay fast in them.
let fast: [SwiftSetting] = [.unsafeFlags(["-O"], .when(configuration: .debug))]

let package = Package(
    name: "GameCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GameCore", targets: ["GameCore", "Synth"])],
    targets: [
        .target(name: "GameCore", swiftSettings: fast),
        .target(name: "Synth", swiftSettings: fast),
        .executableTarget(name: "campaign", dependencies: ["GameCore"]),
        .testTarget(name: "GameCoreTests", dependencies: ["GameCore", "Synth"])
    ]
)
