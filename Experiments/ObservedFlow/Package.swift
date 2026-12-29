// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

// Stage next to Developer using check.py, with Developer's exact dependency lock.
let package = Package(
    name: "ObservedFlow", platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Tools", path: "../../Developer"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0")
    ],
    targets: [
        .macro(name: "ObservationMacros", dependencies: [
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            .product(name: "SwiftSyntaxBuilder", package: "swift-syntax")
        ]),
        .executableTarget(name: "ParcelKit", dependencies: [
            "ObservationMacros", .product(name: "SpecLink", package: "Tools")
        ]),
        .testTarget(name: "ParcelChecks", dependencies: [
            "ParcelKit", .product(name: "SpecTesting", package: "Tools")
        ]),
        .executableTarget(name: "ParcelReview", dependencies: [
            .product(name: "SpecEvidence", package: "Tools")
        ])
    ]
)
