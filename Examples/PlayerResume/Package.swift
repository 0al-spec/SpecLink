// swift-tools-version: 6.4
import PackageDescription

let admission = Target.Dependency.product(name: "Admission", package: "OutcomeGeneration")

let package = Package(
    name: "PlayerResumeExample",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Current", targets: ["Current"]),
        .executable(name: "ScenarioGenerator", targets: ["ScenarioGenerator"]),
        .executable(name: "spec-ontology", targets: ["SpecOntology"])
    ],
    dependencies: [
        .package(name: "OutcomeGeneration", path: "../../Experiments/OutcomeGeneration"),
        .package(name: "Tools", path: "../../Developer"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0"),
        .package(url: "https://github.com/0al-spec/Ontology.git",
                 revision: "4c8bcac2bc89c7b7fae1ebbd0475a53d4af26c95")
    ],
    targets: [
        .plugin(name: "GeneratePlaybackOntology", capability: .buildTool(), dependencies: [
            .product(name: "ontologyc", package: "Ontology")
        ]),
        .target(name: "PlaybackModel", dependencies: [admission], plugins: ["GeneratePlaybackOntology"]),
        .executableTarget(
            name: "Current",
            dependencies: [admission, "PlaybackModel"],
            path: ".",
            exclude: ["Target.swift", "Tests", "Sources", "Plugins", "Ontology", "README.md",
                      "scenarios.json", "SpecScenarios.json"],
            sources: ["Current.swift"]
        ),
        .executableTarget(name: "ScenarioGenerator", dependencies: [
            .product(name: "ScenarioProjection", package: "Tools")
        ]),
        .executableTarget(name: "SpecOntology", dependencies: [
            .product(name: "ScenarioProjection", package: "Tools"),
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax")
        ]),
        .testTarget(name: "SpecOntologyTests", dependencies: [
            "SpecOntology", admission, "PlaybackModel",
            .product(name: "ScenarioProjection", package: "Tools")
        ]),
        .testTarget(name: "ScenarioGeneratorTests", dependencies: [
            .product(name: "ScenarioProjection", package: "Tools")
        ]),
        .testTarget(name: "PlayerResumeTests", dependencies: [
            admission, "PlaybackModel",
            .product(name: "ScenarioProjection", package: "Tools"),
            .product(name: "SwiftProofBindings", package: "Tools")
        ], plugins: [
            .plugin(name: "GenerateSpecScenarios", package: "Tools")
        ])
    ]
)
