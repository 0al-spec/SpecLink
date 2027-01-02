// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "SpecLinkHost",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "SpecLink", targets: ["SpecLink"]),
        .library(name: "SpecEvidence", targets: ["SpecEvidence"]),
        .library(name: "SpecTesting", targets: ["SpecTesting"]),
        .plugin(name: "GenerateSpecCatalog", targets: ["GenerateSpecCatalog"]),
        .executable(name: "spec-catalog", targets: ["SpecCatalog"]),
        .executable(name: "spec-index", targets: ["SpecIndex"]),
        .executable(name: "route-demo", targets: ["RouteDemo"])
    ],
    traits: [
        .trait(name: "CoreTracing", description: "Enable SpecificationCore's diagnostic traces")
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", exact: "4.5.1"),
        .package(url: "https://github.com/jpsim/Yams.git", exact: "6.4.1"),
        .package(name: "SpecLinkSDK", path: ".."),
        .package(path: "../Dependencies/FeaturePassport"),
        .package(
            path: "../Dependencies/SpecificationCore",
            traits: [.trait(name: "Tracing", condition: .when(traits: ["CoreTracing"]))]
        )
    ],
    targets: [
        .macro(name: "SpecLinkMacros", dependencies: [
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax"),
            .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax")
        ]),
        .target(name: "SpecLink", dependencies: [
            "SpecLinkMacros", .product(name: "SpecLinkRuntime", package: "SpecLinkSDK")
        ]),
        .target(name: "SpecTesting", dependencies: ["SpecLink"]),
        .target(name: "CatalogModel", dependencies: [.product(name: "Crypto", package: "swift-crypto")]),
        .target(name: "SpecEvidence", dependencies: [
            "CatalogModel", "FeaturePassport", "Yams", "SpecLink"
        ]),
        .executableTarget(name: "SpecCatalog", dependencies: ["CatalogModel", "SpecEvidence"],
                          resources: [.copy("read-native-bdd.py")]),
        .executableTarget(name: "CatalogGenerator", dependencies: ["CatalogModel"]),
        .plugin(name: "GenerateSpecCatalog", capability: .buildTool(),
                dependencies: ["CatalogGenerator"]),
        .target(name: "OutcomeCommand"),
        .target(name: "ScenarioProjection", dependencies: [
            "OutcomeCommand",
            "CatalogModel", "FeaturePassport", "Yams",
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ]),
        .executableTarget(name: "SpecIndex", dependencies: [
            "CatalogModel", "SpecEvidence", "ScenarioProjection",
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ]),
        .target(name: "RouteExample", dependencies: ["SpecLink", "SpecificationCore"],
                plugins: ["GenerateSpecCatalog"]),
        .target(name: "RouteContracts", dependencies: ["SpecLink", "SpecificationCore"],
                exclude: ["Catalog.json"],
                swiftSettings: [.define("SPECLINK_TARGET_CATALOG")],
                plugins: ["GenerateSpecCatalog"]),
        .executableTarget(name: "RouteDemo", dependencies: ["RouteExample", "SpecLink", "SpecificationCore"]),
        .testTarget(name: "RouteTests", dependencies: ["RouteExample", "SpecLink", "SpecTesting"]),
        .testTarget(name: "RouteContractTests", dependencies: [
            "RouteContracts", "SpecLink", "SpecTesting", "SpecificationCore"
        ]),
        .testTarget(name: "SpecLinkTests", dependencies: ["SpecLink", "SpecTesting", "CatalogModel", "SpecEvidence", "SpecificationCore"])
    ]
)
