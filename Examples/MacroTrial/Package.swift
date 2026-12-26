// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "MacroTrial",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "SpecLinkTools", path: "Toolchain/Developer")],
    targets: [
        .target(name: "RouteExample", dependencies: [.product(name: "SpecLink", package: "SpecLinkTools")],
                plugins: [.plugin(name: "GenerateSpecCatalog", package: "SpecLinkTools")]),
        .executableTarget(name: "RouteDemo", dependencies: [
            "RouteExample", .product(name: "SpecLink", package: "SpecLinkTools")
        ]),
        .testTarget(name: "RouteTests", dependencies: [
            "RouteExample", .product(name: "SpecTesting", package: "SpecLinkTools")
        ])
    ]
)
