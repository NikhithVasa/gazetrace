// swift-tools-version:5.9
import PackageDescription

// Pure-Swift analysis core shared by the iOS app. No UIKit/ARKit imports, so it builds and
// tests on macOS, Linux and the iOS Simulator.
let package = Package(
    name: "GazeTraceKit",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "GazeTraceKit", targets: ["GazeTraceKit"])],
    targets: [
        .target(name: "GazeTraceKit"),
        .testTarget(name: "GazeTraceKitTests", dependencies: ["GazeTraceKit"]),
    ]
)
