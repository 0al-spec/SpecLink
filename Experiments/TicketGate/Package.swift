// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TicketGate",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "Tools", path: "../../Developer")],
    targets: [
        .executableTarget(name: "GateKit", dependencies: [
            .product(name: "SpecLink", package: "Tools")
        ]),
        .testTarget(name: "GateChecks", dependencies: [
            "GateKit", .product(name: "SpecTesting", package: "Tools")
        ])
    ]
)
