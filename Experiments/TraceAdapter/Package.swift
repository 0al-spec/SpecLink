// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TraceAdapter",
    platforms: [.macOS(.v13)],
    products: [.library(name: "SpecLinkTrace", targets: ["SpecLinkTrace"])],
    dependencies: [
        .package(name: "SpecLink", path: "../.."),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", exact: "0.1.0")
    ],
    targets: [
        .target(name: "SpecLinkTrace", dependencies: [
            .product(name: "SpecLinkRuntime", package: "SpecLink"),
            .product(name: "SpecificationTrace", package: "SpecificationTrace")
        ]),
        .testTarget(name: "SpecLinkTraceTests", dependencies: [
            "SpecLinkTrace",
            .product(name: "SpecificationTrace", package: "SpecificationTrace")
        ])
    ]
)
