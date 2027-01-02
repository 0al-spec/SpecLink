import PackagePlugin

@main
struct GeneratePlaybackOntology: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let source = context.package.directoryURL.appendingPathComponent("Ontology/package.yaml")
        let output = context.pluginWorkDirectoryURL
        // SwiftPM bundles JSON outputs as resources. The verifier regenerates
        // normalized IR independently in a fresh directory before building Current.
        return [.buildCommand(
            displayName: "Generate the playback ontology SDK",
            executable: try context.tool(named: "ontologyc").url,
            arguments: ["compile", source.path, "--target", "swift", "--out", output.path],
            inputFiles: [source],
            outputFiles: [output.appendingPathComponent("Ontology.generated.swift")]
        )]
    }
}
