// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ZeroBreachApp",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ZeroBreachApp", targets: ["ZeroBreachApp"]),
        .executable(name: "ZeroBreachGuard", targets: ["ZeroBreachGuard"])
    ],
    targets: [
        // Shared device inventory, risk scoring, live watcher and stores.
        .target(
            name: "GuardCore",
            path: "Sources/GuardCore"
        ),
        .executableTarget(
            name: "ZeroBreachApp",
            dependencies: ["GuardCore"],
            path: "Sources/ZeroBreachApp"
        ),
        // Background menu bar helper, bundled as a login item inside Zero Breach.app.
        .executableTarget(
            name: "ZeroBreachGuard",
            dependencies: ["GuardCore"],
            path: "Sources/ZeroBreachGuard"
        ),
        .testTarget(
            name: "ZeroBreachAppTests",
            dependencies: ["ZeroBreachApp", "GuardCore"],
            path: "Tests/ZeroBreachAppTests"
        )
    ]
)
