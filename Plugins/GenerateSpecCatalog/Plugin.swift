import Foundation
import PackagePlugin

@main
struct GenerateSpecCatalog: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        // Target-local selection is explicit. A missing input must fail the build.
        let source: URL
        if let module = target as? SwiftSourceModuleTarget,
           module.compilationConditions.contains("SPECLINK_TARGET_CATALOG") {
            source = module.directoryURL.appendingPathComponent("Catalog.json")
        } else {
            source = context.package.directoryURL.appendingPathComponent("Catalog.json")
        }
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("SpecCatalog.generated.swift")
        return [.buildCommand(
            displayName: "Check catalog and generate typed specification references",
            executable: try context.tool(named: "CatalogGenerator").url,
            arguments: [source.path, output.path],
            inputFiles: [source], outputFiles: [output]
        )]
    }
}
