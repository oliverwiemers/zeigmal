// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Zeigmal",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ZeigmalCore"),
        .executableTarget(name: "Zeigmal", dependencies: ["ZeigmalCore"]),
        .testTarget(name: "ZeigmalCoreTests", dependencies: ["ZeigmalCore"]),
    ]
)
