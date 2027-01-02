// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "OutcomeGeneration",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "Admission", targets: ["Admission"]),
        .executable(name: "OutcomeDemo", targets: ["Driver"])
    ],
    dependencies: [
        .package(name: "Tools", path: "../../Developer"),
        .package(url: "https://github.com/apple/swift-crypto.git", exact: "4.5.1"),
        .package(url: "https://github.com/0al-spec/FeaturePassport.git",
                 revision: "d41deca2cd548d21a8599fd6532dac493697b10e")
    ],
    targets: [
        .executableTarget(name: "OutcomeGenerator", dependencies: [
            .product(name: "OutcomeCommand", package: "Tools"),
            .product(name: "Crypto", package: "swift-crypto"),
            .product(name: "FeaturePassport", package: "FeaturePassport")
        ]),
        .plugin(name: "GenerateOutcomes", capability: .buildTool(), dependencies: ["OutcomeGenerator"],
                path: "Plugins/OutcomeGeneration"),
        .target(name: "Admission", dependencies: [
            .product(name: "SpecLink", package: "Tools")
        ], path: "Sources/Demo", plugins: ["GenerateOutcomes"]),
        .executableTarget(name: "Driver", dependencies: ["Admission"])
    ]
)
