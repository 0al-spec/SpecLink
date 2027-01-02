// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

// These tools use the same Git runtime as the standalone application.
// Keep Route, its pinned SpecificationCore dependency and repository tests in Host.
let package = Package(
    name: "SpecLinkDeveloper",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "SpecLink", targets: ["SpecLink"]),
        .library(name: "SpecEvidence", targets: ["SpecEvidence"]),
        .library(name: "SpecTesting", targets: ["SpecTesting"]),
        .library(name: "OutcomeCommand", targets: ["OutcomeCommand"]),
        .library(name: "ScenarioProjection", targets: ["ScenarioProjection"]),
        .library(name: "SwiftProofBindings", targets: ["SwiftProofBindings"]),
        .executable(name: "spec-scenarios", targets: ["SpecScenarios"]),
        .plugin(name: "GenerateSpecScenarios", targets: ["GenerateSpecScenarios"]),
        .plugin(name: "GenerateSpecCatalog", targets: ["GenerateSpecCatalog"]),
        .executable(name: "spec-catalog", targets: ["SpecCatalog"]),
        .executable(name: "spec-index", targets: ["SpecIndex"]),
        .executable(name: "spec-proof", targets: ["ParcelProofGenerator"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", exact: "5.4.0"),
        .package(url: "https://github.com/jpsim/Yams.git", exact: "6.4.1"),
        .package(url: "https://github.com/0al-spec/SpecLink.git",
                 revision: "d2f1b78d021ed47392e5c1f9238ee489efe5ab6d"),
        .package(url: "https://github.com/0al-spec/FeaturePassport.git",
                 revision: "05d67e706951cdeb48f5d05f14d450fa8f4ef8b7")
    ],
    targets: [
        .macro(name: "SpecLinkMacros", dependencies: [
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax"),
            .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax")
        ]),
        .target(name: "SpecLink", dependencies: [
            "SpecLinkMacros", .product(name: "SpecLinkRuntime", package: "SpecLink")
        ]),
        .target(name: "SpecTesting", dependencies: ["SpecLink"]),
        .target(name: "CatalogModel", dependencies: [.product(name: "Crypto", package: "swift-crypto")]),
        .target(name: "SpecEvidence", dependencies: [
            "CatalogModel", "Yams", "SpecLink",
            .product(name: "FeaturePassport", package: "FeaturePassport")
        ]),
        .executableTarget(name: "SpecCatalog", dependencies: ["CatalogModel", "SpecEvidence"],
                          resources: [.copy("read-native-bdd.py")]),
        .executableTarget(name: "CatalogGenerator", dependencies: ["CatalogModel"]),
        .plugin(name: "GenerateSpecCatalog", capability: .buildTool(),
                dependencies: ["CatalogGenerator"]),
        .target(name: "SwiftProofBindings", dependencies: ["ScenarioProjection"]),
        .executableTarget(name: "ParcelProofGenerator", dependencies: [
            "SwiftProofBindings", "CatalogModel", "SpecEvidence", "Yams"
        ]),
        .target(name: "OutcomeCommand"),
        .target(name: "ScenarioProjection", dependencies: [
            "OutcomeCommand",
            "CatalogModel", "Yams", .product(name: "FeaturePassport", package: "FeaturePassport"),
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ]),
        .executableTarget(name: "SpecScenarios", dependencies: ["ScenarioProjection"]),
        .plugin(name: "GenerateSpecScenarios", capability: .buildTool(), dependencies: ["SpecScenarios"]),
        .testTarget(name: "ScenarioProjectionTests", dependencies: ["ScenarioProjection", "SwiftProofBindings"]),
        .executableTarget(name: "SpecIndex", dependencies: [
            "CatalogModel", "SpecEvidence", "ScenarioProjection",
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ]),
    ]
)
