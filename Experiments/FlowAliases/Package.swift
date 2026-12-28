// swift-tools-version: 6.4
import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "FlowAliases",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "TrialSurface", targets: ["TrialSurface"]),
        .executable(name: "role-index", targets: ["RoleIndex"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0")
    ],
    targets: [
        .macro(name: "FlowPeers", dependencies: [
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax"),
            .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax")
        ]),
        .target(name: "TrialSurface", dependencies: ["FlowPeers"]),
        .executableTarget(name: "RoleIndex", dependencies: [
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ])
    ]
)
