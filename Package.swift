// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RunDeck",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "RunDeck", targets: ["RunDeck"])
    ],
    targets: [
        .target(name: "CDeckProcess"),
        .target(name: "RunDeckCore", dependencies: ["CDeckProcess"], resources: [.process("Resources")]),
        .executableTarget(name: "RunDeck", dependencies: ["RunDeckCore"]),
        .testTarget(name: "RunDeckCoreTests", dependencies: ["RunDeckCore"])
    ]
)
