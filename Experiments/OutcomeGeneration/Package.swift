// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "OutcomeGeneration",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "OutcomeDemo", targets: ["Demo"])],
    dependencies: [
        .package(name: "Tools", path: "../../Developer"),
        .package(url: "https://github.com/0al-spec/FeaturePassport.git",
                 revision: "d41deca2cd548d21a8599fd6532dac493697b10e")
    ],
    targets: [
        .executableTarget(name: "OutcomeGenerator", dependencies: [
            .product(name: "FeaturePassport", package: "FeaturePassport")
        ]),
        .plugin(name: "GenerateOutcomes", capability: .buildTool(), dependencies: ["OutcomeGenerator"],
                path: "Plugins/OutcomeGeneration"),
        .executableTarget(name: "Demo", dependencies: [
            .product(name: "SpecLink", package: "Tools")
        ], plugins: ["GenerateOutcomes"])
    ]
)
