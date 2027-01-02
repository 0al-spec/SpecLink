// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ParcelProof",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Tools", path: "../../Developer"),
        .package(path: "../../Dependencies/SpecificationCore")
    ],
    targets: [
        .target(name: "ParcelKit", dependencies: [
            .product(name: "SpecLink", package: "Tools"),
            .product(name: "SpecificationCore", package: "SpecificationCore")
        ]),
        .testTarget(name: "ParcelChecks", dependencies: [
            "ParcelKit", .product(name: "SpecTesting", package: "Tools")
        ])
    ]
)
