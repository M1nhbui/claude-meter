// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ClaudeMeter",
    platforms: [.macOS(.v14)],
    targets: [
        // Reading and calculations. No user interface, so it is easy to test.
        .target(name: "MeterCore"),
        // The menu bar app.
        .executableTarget(name: "ClaudeMeter", dependencies: ["MeterCore"]),
        // Test program. Swift's own test frameworks need the full Xcode.
        .executableTarget(name: "MeterChecks", dependencies: ["MeterCore"]),
    ]
)
