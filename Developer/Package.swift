// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

// These tools use the same Git runtime as the standalone application.
// Keep Route, its patched SpecificationCore dependency and repository tests in Host.
let package = Package(
    name: "SpecLinkDeveloper",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "SpecLink", targets: ["SpecLink"]),
        .library(name: "SpecEvidence", targets: ["SpecEvidence"]),
        .library(name: "SpecTesting", targets: ["SpecTesting"]),
        .plugin(name: "GenerateSpecCatalog", targets: ["GenerateSpecCatalog"]),
        .executable(name: "spec-catalog", targets: ["SpecCatalog"]),
        .executable(name: "spec-index", targets: ["SpecIndex"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", exact: "4.5.1"),
        .package(url: "https://github.com/jpsim/Yams.git", exact: "6.2.2"),
        .package(url: "https://github.com/0al-spec/SpecLink.git",
                 revision: "172e014b939be4cc33b0e90d8e147ce049f556af"),
        .package(url: "https://github.com/0al-spec/FeaturePassport.git",
                 revision: "d41deca2cd548d21a8599fd6532dac493697b10e")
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
        .executableTarget(name: "SpecIndex", dependencies: [
            "CatalogModel", "SpecEvidence",
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ]),
    ]
)
