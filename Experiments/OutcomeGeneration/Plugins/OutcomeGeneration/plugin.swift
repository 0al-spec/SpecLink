import Foundation
import PackagePlugin

@main
struct GenerateOutcomes: BuildToolPlugin {
    private struct Contract: Decodable { let passport: String }
    private enum InputError: Error { case unsafePath, invalidInput }

    // Inspect each existing component before following it. An input may not
    // redirect the sandboxed tool to a different file through a symlink.
    private func requireFile(_ url: URL, directory: Bool = false) throws {
        let info = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey])
        guard info.isSymbolicLink == false, (directory ? info.isDirectory : info.isRegularFile) == true else {
            throw InputError.invalidInput
        }
    }

    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let root = context.package.directoryURL
        let experiments = root.deletingLastPathComponent()
        let bindings = root.appendingPathComponent("bindings.json")
        let contracts = root.appendingPathComponent("contracts.json")
        try requireFile(bindings)
        try requireFile(contracts)
        let bytes = try Data(contentsOf: contracts)
        let rows = try JSONDecoder().decode([Contract].self, from: bytes)
        var inputs = [bindings, contracts]
        for row in rows {
            guard row.passport.range(of: #"^[A-Za-z0-9_-]+/passport\.json\z"#,
                                     options: .regularExpression) != nil else { throw InputError.unsafePath }
            let passport = experiments.appendingPathComponent(row.passport)
            try requireFile(passport.deletingLastPathComponent(), directory: true)
            try requireFile(passport)
            inputs.append(passport)
        }
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("Outcome.generated.swift")
        return [.buildCommand(
            displayName: "Validate passport bindings and generate outcome checks",
            executable: try context.tool(named: "OutcomeGenerator").url,
            arguments: (inputs + [output]).map(\.path),
            environment: ["OUTCOME_PLUGIN_CONTRACTS": bytes.base64EncodedString()],
            inputFiles: inputs, outputFiles: [output]
        )]
    }
}
