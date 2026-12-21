// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "ParcelLabels",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "parcel-run", targets: ["ParcelRun"]),
        .executable(name: "parcel-review", targets: ["ParcelReview"])
    ],
    dependencies: [.package(name: "SpecLinkTools", path: "Toolchain/Developer")],
    targets: [
        .target(name: "ParcelKit", dependencies: [.product(name: "SpecLink", package: "SpecLinkTools")],
                plugins: [.plugin(name: "GenerateSpecCatalog", package: "SpecLinkTools")]),
        .executableTarget(name: "ParcelRun", dependencies: [
            "ParcelKit", .product(name: "SpecLink", package: "SpecLinkTools")
        ]),
        .executableTarget(name: "ParcelReview", dependencies: [
            .product(name: "SpecEvidence", package: "SpecLinkTools")
        ]),
        .testTarget(name: "ParcelChecks", dependencies: [
            "ParcelKit", .product(name: "SpecTesting", package: "SpecLinkTools")
        ])
    ]
)
