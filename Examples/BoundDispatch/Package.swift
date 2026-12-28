// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "BoundDispatch",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "Tools", path: "../../Developer")],
    targets: [
        .executableTarget(name: "ParcelKit", dependencies: [
            .product(name: "SpecLink", package: "Tools")
        ]),
        .testTarget(name: "ParcelChecks", dependencies: [
            "ParcelKit", .product(name: "SpecTesting", package: "Tools")
        ]),
        .executableTarget(name: "ParcelReview", dependencies: [
            .product(name: "SpecEvidence", package: "Tools")
        ])
    ]
)
