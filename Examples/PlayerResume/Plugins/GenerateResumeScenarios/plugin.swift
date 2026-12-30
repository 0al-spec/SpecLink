import Foundation
import PackagePlugin

@main
struct GenerateResumeScenarios: BuildToolPlugin {
    private enum InputError: Error { case invalidFile(URL) }

    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let example = context.package.directoryURL
        let repository = example.deletingLastPathComponent().deletingLastPathComponent()
        let inputs = [
            example.appendingPathComponent("scenarios.json"),
            repository.appendingPathComponent(".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0052.yaml"),
            repository.appendingPathComponent("Experiments/PlayerResume/passport.json"),
            repository.appendingPathComponent("Experiments/PlayerResume/pilot.py"),
            repository.appendingPathComponent("Experiments/OutcomeGeneration/bindings.json"),
            repository.appendingPathComponent("Experiments/OutcomeGeneration/contracts.json")
        ]
        // The records live outside the test target. Do not follow a redirected input into another checkout.
        for input in inputs {
            guard input.resolvingSymlinksInPath().path == input.path,
                  try input.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw InputError.invalidFile(input)
            }
        }
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("ResumeScenarios.generated.swift")
        return [.buildCommand(
            displayName: "Bind PlayerResume tests to canonical BDD scenarios",
            executable: try context.tool(named: "ScenarioGenerator").url,
            arguments: (inputs + [output]).map(\.path),
            inputFiles: inputs, outputFiles: [output]
        )]
    }
}
