// swift-tools-version: 6.4
import PackageDescription

let admission = Target.Dependency.product(name: "Admission", package: "OutcomeGeneration")

let package = Package(
    name: "PlayerResumeExample",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "OutcomeGeneration", path: "../../Experiments/OutcomeGeneration"),
        .package(url: "https://github.com/0al-spec/FeaturePassport.git",
                 revision: "d41deca2cd548d21a8599fd6532dac493697b10e"),
        .package(url: "https://github.com/jpsim/Yams.git", exact: "6.2.2")
    ],
    targets: [
        .executableTarget(
            name: "Current",
            dependencies: [admission],
            path: ".",
            exclude: ["Target.swift", "Tests", "Sources", "Plugins", "README.md", "scenarios.json"],
            sources: ["Current.swift"]
        ),
        .executableTarget(name: "ScenarioGenerator", dependencies: [
            "Yams", .product(name: "FeaturePassport", package: "FeaturePassport")
        ]),
        .plugin(name: "GenerateResumeScenarios", capability: .buildTool(), dependencies: ["ScenarioGenerator"]),
        .testTarget(name: "ScenarioGeneratorTests", dependencies: ["ScenarioGenerator"]),
        .testTarget(name: "PlayerResumeTests", dependencies: [admission], plugins: ["GenerateResumeScenarios"])
    ]
)
