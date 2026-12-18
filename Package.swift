// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RunDeck",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "RunDeck", targets: ["RunDeck"])
    ],
    targets: [
        .target(name: "CDeckProcess"),
        .target(name: "RunDeckCore", dependencies: ["CDeckProcess"]),
        .executableTarget(name: "RunDeck", dependencies: ["RunDeckCore"]),
        .testTarget(name: "RunDeckCoreTests", dependencies: ["RunDeckCore"])
    ]
)
