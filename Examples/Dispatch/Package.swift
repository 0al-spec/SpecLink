// swift-tools-version: 6.4
import Foundation
import PackageDescription

// This trial opts into the prepared developer tools as well as the runtime.
// The harness checks the checkout revision before starting SwiftPM.
guard let sdk = ProcessInfo.processInfo.environment["SPECLINK_CHECKOUT"], !sdk.isEmpty else {
    fatalError("Set SPECLINK_CHECKOUT to the prepared SDK checkout")
}

let package = Package(
    name: "ParcelLabels",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "parcel-run", targets: ["ParcelRun"]),
        .executable(name: "parcel-review", targets: ["ParcelReview"])
    ],
    dependencies: [.package(name: "SpecLinkHost", path: sdk + "/Host")],
    targets: [
        .target(name: "ParcelKit", dependencies: [.product(name: "SpecLink", package: "SpecLinkHost")],
                plugins: [.plugin(name: "GenerateSpecCatalog", package: "SpecLinkHost")]),
        .executableTarget(name: "ParcelRun", dependencies: [
            "ParcelKit", .product(name: "SpecLink", package: "SpecLinkHost")
        ]),
        .executableTarget(name: "ParcelReview", dependencies: [
            .product(name: "SpecEvidence", package: "SpecLinkHost")
        ]),
        .testTarget(name: "ParcelChecks", dependencies: [
            "ParcelKit", .product(name: "SpecTesting", package: "SpecLinkHost")
        ])
    ]
)
