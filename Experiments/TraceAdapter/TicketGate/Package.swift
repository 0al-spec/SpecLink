// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TicketGate",
    platforms: [.macOS(.v13)],
    products: [.library(name: "TicketGate", targets: ["TicketGate"])],
    dependencies: [
        .package(path: ".."),
        .package(name: "SpecLink", path: "../../.."),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", exact: "0.1.0")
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
