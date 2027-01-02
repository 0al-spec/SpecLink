// swift-tools-version: 6.4
import PackageDescription

let addresses = Target.Dependency.product(name: "SwiftProofBindings", package: "Tools")
let package = Package(
    name: "GeneratedPlayer",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "Tools", path: "../../Developer")],
    targets: [
        .executableTarget(name: "GeneratePlayerTests", dependencies: [
            addresses, .product(name: "ScenarioProjection", package: "Tools")
        ]),
        .target(name: "PlayerFixture"),
        .testTarget(name: "GeneratedPlayerTests", dependencies: ["PlayerFixture", addresses])
    ]
)
