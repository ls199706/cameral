// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CardProbe",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "CardProbe", path: "Sources/CardProbe"),
    ]
)
