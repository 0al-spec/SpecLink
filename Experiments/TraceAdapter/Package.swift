// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TraceAdapter",
    platforms: [.macOS(.v13)],
    products: [.library(name: "SpecLinkTrace", targets: ["SpecLinkTrace"])],
    dependencies: [
        .package(name: "SpecLink", path: "../.."),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", revision: "f2bdbeeb4c16b84a9ec603efe63c3495cdf0570d")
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
