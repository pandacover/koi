// swift-tools-version: 5.10
import PackageDescription

var targets: [Target] = [
    .target(name: "Worlds"),
    .testTarget(name: "WorldsTests", dependencies: ["Worlds"]),
    .executableTarget(name: "Proof", dependencies: ["Worlds"])
]
#if os(macOS)
targets.append(.executableTarget(name: "Still", dependencies: ["Worlds"]))
#endif

let package = Package(name: "Still", platforms: [.macOS(.v14)], targets: targets)
