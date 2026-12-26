// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "RouteObservation",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "Tools", path: "../../Developer")],
    targets: [
        .executableTarget(name: "RouteObservation", dependencies: [
            .product(name: "SpecLink", package: "Tools"),
            .product(name: "SpecEvidence", package: "Tools")
        ])
    ]
)
