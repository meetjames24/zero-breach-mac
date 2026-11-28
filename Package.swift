// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ZeroBreachApp",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ZeroBreachApp", targets: ["ZeroBreachApp"])
    ],
    targets: [
        .executableTarget(
            name: "ZeroBreachApp",
            path: "Sources/ZeroBreachApp"
        )
    ]
)
