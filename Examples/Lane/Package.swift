// swift-tools-version: 6.4
import Foundation
import PackageDescription

// A prepared local development dependency for this fixture.
let checkout = ProcessInfo.processInfo.environment["SPECLINK_CHECKOUT"] ?? "../.."
let package = Package(
    name: "Lane", platforms: [.macOS(.v13)],
    dependencies: [.package(name: "SpecLink", path: checkout + "/Host")],
    targets: [
        .target(name: "LaneKit", dependencies: [.product(name: "SpecLink", package: "SpecLink")],
                plugins: [.plugin(name: "GenerateSpecCatalog", package: "SpecLink")]),
        .testTarget(name: "LaneChecks", dependencies: ["LaneKit", .product(name: "SpecTesting", package: "SpecLink")])
    ]
)
