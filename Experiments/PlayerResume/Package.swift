// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "PlayerResume",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(name: "SpecLink", path: "../.."),
        .package(path: "../TraceAdapter"),
        .package(url: "https://github.com/SoundBlaster/SpecificationTrace.git", exact: "0.1.0")
    ],
    targets: [
        .executableTarget(name: "PlayerResume", dependencies: [
            .product(name: "SpecLinkRuntime", package: "SpecLink"),
            .product(name: "SpecLinkTrace", package: "TraceAdapter"),
            .product(name: "SpecificationTrace", package: "SpecificationTrace")
        ]),
        .executableTarget(name: "ResumeOutcome", dependencies: [
            .product(name: "SpecLinkRuntime", package: "SpecLink")
        ]),
        .testTarget(name: "PlayerResumeTests", dependencies: ["PlayerResume"])
    ]
)
