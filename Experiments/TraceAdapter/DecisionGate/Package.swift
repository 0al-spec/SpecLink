// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "DecisionGate",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(path: "../TicketGate"),
        .package(path: ".."),
        .package(url: "https://github.com/SoundBlaster/SpecificationCore.git", exact: "2.3.0", traits: ["Tracing"]),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", exact: "0.1.0"),
        .package(url: "https://github.com/SoundBlaster/SwiftDecision.git", exact: "0.10.0")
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
