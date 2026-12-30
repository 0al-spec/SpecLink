import Foundation
import PackagePlugin

@main
struct GenerateOutcomes: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let root = context.package.directoryURL
        let experiments = root.deletingLastPathComponent()
        let inputs = [root.appendingPathComponent("bindings.json"),
                      experiments.appendingPathComponent("TicketGate/passport.json"),
                      experiments.appendingPathComponent("PlayerResume/passport.json")]
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("Outcome.generated.swift")
        return [.buildCommand(
            displayName: "Validate passport bindings and generate outcome checks",
            executable: try context.tool(named: "OutcomeGenerator").url,
            arguments: (inputs + [output]).map(\.path), inputFiles: inputs, outputFiles: [output]
        )]
    }
}
