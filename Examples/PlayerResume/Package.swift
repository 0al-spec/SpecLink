// swift-tools-version: 6.4
import PackageDescription

let admission = Target.Dependency.product(name: "Admission", package: "OutcomeGeneration")

let package = Package(
    name: "PlayerResumeExample",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "OutcomeGeneration", path: "../../Experiments/OutcomeGeneration")
    ],
    targets: [
        .executableTarget(
            name: "Current",
            dependencies: [admission],
            path: ".",
            exclude: ["Target.swift", "Tests", "README.md"],
            sources: ["Current.swift"]
        ),
        .testTarget(name: "PlayerResumeTests", dependencies: [admission])
    ]
)
