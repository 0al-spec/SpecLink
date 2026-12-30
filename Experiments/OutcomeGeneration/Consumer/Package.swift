// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "AdmissionConsumer",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "Gate", path: "..")],
    targets: [
        .executableTarget(name: "Consumer", dependencies: [
            .product(name: "Admission", package: "Gate")
        ])
    ]
)
