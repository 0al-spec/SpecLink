// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TicketGate",
    platforms: [.macOS(.v13)],
    products: [.library(name: "TicketGate", targets: ["TicketGate"])],
    dependencies: [
        .package(path: ".."),
        .package(name: "SpecLink", path: "../../.."),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", revision: "f2bdbeeb4c16b84a9ec603efe63c3495cdf0570d")
    ],
    targets: [
        .target(name: "TicketGate", dependencies: [
            .product(name: "SpecLinkTrace", package: "TraceAdapter"),
            .product(name: "SpecLinkRuntime", package: "SpecLink"),
            .product(name: "SpecificationTrace", package: "SpecificationTrace")
        ]),
        .testTarget(name: "TicketGateTests", dependencies: [
            "TicketGate",
            .product(name: "SpecLinkTrace", package: "TraceAdapter"),
            .product(name: "SpecificationTrace", package: "SpecificationTrace")
        ])
    ]
)
