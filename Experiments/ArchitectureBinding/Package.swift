// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ArchitectureBinding",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/0al-spec/Hypercode.git",
                 revision: "7d23efdc9976226a21e1fc301730940d62097607"),
        .package(url: "https://github.com/apple/swift-crypto", from: "3.0.0"),
        .package(url: "https://github.com/swiftlang/swift-syntax", exact: "510.0.3")
    ],
    targets: [
        .target(name: "CatalogModel", dependencies: [.product(name: "Crypto", package: "swift-crypto")]),
        .executableTarget(name: "ArchitectureBinding", dependencies: [
            "CatalogModel", .product(name: "Hypercode", package: "Hypercode"),
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ]),
        .testTarget(name: "ArchitectureBindingTests", dependencies: ["ArchitectureBinding", "CatalogModel"])
    ]
)
