// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Lane", platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/0al-spec/SpecLink.git",
                 revision: "172e014b939be4cc33b0e90d8e147ce049f556af"),
        .package(name: "Tools", path: "Toolchain/Developer")
    ],
    targets: [
        .target(name: "LaneKit", dependencies: [.product(name: "SpecLink", package: "Tools")],
                plugins: [.plugin(name: "GenerateSpecCatalog", package: "Tools")]),
        .executableTarget(name: "Visit", dependencies: [
            "LaneKit", .product(name: "SpecLinkRuntime", package: "SpecLink")
        ], swiftSettings: [.define("BOUND_LANE")]),
        .testTarget(name: "LaneChecks", dependencies: [
            "LaneKit", .product(name: "SpecTesting", package: "Tools")
        ])
    ]
)
