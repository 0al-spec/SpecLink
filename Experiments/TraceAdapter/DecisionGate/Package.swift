// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "DecisionGate",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(path: "../TicketGate"),
        .package(path: ".."),
        .package(url: "https://github.com/SoundBlaster/SpecificationCore.git", revision: "e8f72c2133a1d87a8dadfaafe21e2db72230dd89", traits: ["Tracing"]),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", revision: "f2bdbeeb4c16b84a9ec603efe63c3495cdf0570d"),
        .package(url: "https://github.com/SoundBlaster/SwiftDecision.git", revision: "35a1ac4dcf1295856c01ee03abbd96df5c07f9ad")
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
