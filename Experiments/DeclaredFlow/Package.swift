// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

// Stage next to Developer using check.py, with Developer's exact dependency lock.
let package = Package(
    name: "DeclaredFlow", platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Tools", path: "../../Developer"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0")
    ],
    targets: [
        .target(name: "PinnedFlow", resources: [.embedInCode("Catalog.json"), .embedInCode("mapping.json")]),
        .macro(name: "DeclarationMacros", dependencies: [
            "PinnedFlow",
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            .product(name: "SwiftSyntaxBuilder", package: "swift-syntax")
        ]),
        .executableTarget(name: "ParcelKit", dependencies: [
            "DeclarationMacros", .product(name: "SpecLink", package: "Tools")
        ]),
        .testTarget(name: "ParcelChecks", dependencies: [
            "ParcelKit", .product(name: "SpecTesting", package: "Tools")
        ]),
        .executableTarget(name: "ParcelReview", dependencies: [
            .product(name: "SpecEvidence", package: "Tools")
        ])
    ]
)
