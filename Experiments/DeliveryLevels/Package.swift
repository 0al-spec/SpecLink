// swift-tools-version: 6.4
import PackageDescription

let dependencies: [Package.Dependency] = [
    .package(url: "https://github.com/apple/swift-crypto.git", exact: "5.4.0"),
    .package(name: "SpecLink", path: "../.."),
    .package(path: "../TraceAdapter"),
    .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", exact: "0.1.0")
]

var targets: [Target] = [
    .target(name: "DeliveryLevels", dependencies: [.product(name: "Crypto", package: "swift-crypto")]),
    .executableTarget(name: "DeliveryReport", dependencies: ["DeliveryLevels"]),
    .testTarget(name: "DeliveryLevelsTests", dependencies: ["DeliveryLevels"])
]

#if os(macOS)
targets.append(.executableTarget(name: "PlayerResume", dependencies: [
    "DeliveryLevels",
    .product(name: "SpecLinkRuntime", package: "SpecLink"),
    .product(name: "SpecLinkTrace", package: "TraceAdapter"),
    .product(name: "SpecificationTrace", package: "SpecificationTrace")
]))
#endif

let package = Package(
    name: "DeliveryLevels",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "delivery-report", targets: ["DeliveryReport"])
    ],
    dependencies: dependencies,
    targets: targets
)
