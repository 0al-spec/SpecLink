// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "DecisionGate",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(path: "../TicketGate"),
        .package(path: ".."),
        .package(url: "https://github.com/SoundBlaster/SpecificationCore.git", revision: "2d02183a7dbd437acf92085f0997bb678c80a12a", traits: ["Tracing"]),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", exact: "0.1.0"),
        .package(url: "https://github.com/SoundBlaster/SwiftDecision.git", revision: "a8234e1b2e5ac5126ee05584d17a7a7cc40bae0b")
    ],
    targets: [
        .testTarget(name: "DecisionGateTests", dependencies: [
            .product(name: "TicketGate", package: "TicketGate"),
            .product(name: "SpecificationCore", package: "SpecificationCore"),
            .product(name: "SpecificationTrace", package: "SpecificationTrace"),
            .product(name: "SpecLinkTrace", package: "TraceAdapter"),
            .product(name: "SwiftDecision", package: "SwiftDecision")
        ])
    ]
)
