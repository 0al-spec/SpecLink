// swift-tools-version: 6.4
import PackageDescription

// The application package has no host tools, macros or package dependencies.
let package = Package(
    name: "SpecLink",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "SpecLinkRuntime", targets: ["SpecLinkRuntime"])],
    targets: [.target(name: "SpecLinkRuntime")]
)
