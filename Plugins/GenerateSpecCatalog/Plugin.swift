import PackagePlugin

@main
struct GenerateSpecCatalog: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let source = context.package.directoryURL.appendingPathComponent("Catalog.json")
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("SpecCatalog.generated.swift")
        return [.buildCommand(
            displayName: "Check catalog and generate typed specification references",
            executable: try context.tool(named: "CatalogGenerator").url,
            arguments: [source.path, output.path],
            inputFiles: [source], outputFiles: [output]
        )]
    }
}
