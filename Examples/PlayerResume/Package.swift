// swift-tools-version: 6.4
import PackageDescription

let admission = Target.Dependency.product(name: "Admission", package: "OutcomeGeneration")

let package = Package(
    name: "PlayerResumeExample",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "OutcomeGeneration", path: "../../Experiments/OutcomeGeneration"),
        .package(name: "Tools", path: "../../Developer")
    ],
    targets: [
        .executableTarget(
            name: "Current",
            dependencies: [admission],
            path: ".",
            exclude: ["Target.swift", "Tests", "Sources", "README.md", "scenarios.json", "SpecScenarios.json"],
            sources: ["Current.swift"]
        ),
        .executableTarget(name: "ScenarioGenerator", dependencies: [
            .product(name: "ScenarioProjection", package: "Tools")
        ]),
        .testTarget(name: "ScenarioGeneratorTests", dependencies: [
            .product(name: "ScenarioProjection", package: "Tools")
        ]),
        .testTarget(name: "PlayerResumeTests", dependencies: [
            admission,
            .product(name: "SwiftProofBindings", package: "Tools")
        ], plugins: [
            .plugin(name: "GenerateSpecScenarios", package: "Tools")
        ])
    ]
)
