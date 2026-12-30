import Foundation
import PackagePlugin

@main
struct GenerateSpecScenarios: BuildToolPlugin {
    private enum InputError: Error { case invalidInput(URL), invalidDepth }

    private struct Plan: Decodable {
        struct File: Decodable { let path: String }
        struct Outcome: Decodable { let map, plan, bindings, contracts: String }
        let node, passport, declaration: File
        let outcome: Outcome?
        let workspaceDepth: Int?
    }

    private func requireFile(_ file: URL) throws {
        guard file.resolvingSymlinksInPath().path == file.path,
              try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw InputError.invalidInput(file)
        }
    }

    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let package = context.package.directoryURL
        let configuration = package.appendingPathComponent("SpecScenarios.json")
        try requireFile(configuration)
        let data = try Data(contentsOf: configuration)
        let plan = try JSONDecoder().decode(Plan.self, from: data)
        var root = package
        var paths = [plan.node.path, plan.passport.path, plan.declaration.path]
        if let adapter = plan.outcome {
            paths += [adapter.map, adapter.plan, adapter.bindings, adapter.contracts]
        }
        if let depth = plan.workspaceDepth {
            guard plan.outcome != nil, (1...8).contains(depth) else { throw InputError.invalidDepth }
            for _ in 0..<depth {
                guard !FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path) else {
                    throw InputError.invalidDepth
                }
                root.deleteLastPathComponent()
            }
            try requireFile(root.appendingPathComponent(".specgraph-workspace/specgraph.project.yaml"))
        }
        let sources = try paths.map { path in
            guard !path.contains("\\") && !path.contains("\0") &&
                  !path.split(separator: "/", omittingEmptySubsequences: false).contains(where: {
                    $0.isEmpty || $0 == "." || $0 == ".."
                  }) else { throw InputError.invalidInput(configuration) }
            let file = root.appendingPathComponent(path)
            try requireFile(file)
            return file
        }
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("SpecScenarios.generated.swift")
        return [.buildCommand(
            displayName: "Validate the Swift declaration, passport and canonical BDD scenarios",
            executable: try context.tool(named: "SpecScenarios").url,
            arguments: [configuration.path, output.path],
            environment: ["SPECLINK_SCENARIO_INPUT": data.base64EncodedString()],
            inputFiles: [configuration] + sources, outputFiles: [output]
        )]
    }
}
