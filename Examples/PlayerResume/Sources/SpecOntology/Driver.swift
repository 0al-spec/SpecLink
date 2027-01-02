import Foundation
import ScenarioProjection

@main
enum OntologyCLI {
    static func main() throws {
        let args = CommandLine.arguments
        let report: Report
        if args.count != 2 {
            report = PlayerCheck.unresolved("usage from repository root: spec-ontology ontology.normalized.json")
        } else if args[1] == "--generation-failed" {
            report = PlayerCheck.unresolved("restore ontologyc and recompile \(PlayerCheck.example)/Ontology/package.yaml")
        } else {
            let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            let root = cwd.path.hasSuffix("/\(PlayerCheck.example)") ? cwd.deletingLastPathComponent().deletingLastPathComponent() : cwd
            report = PlayerCheck.check(root: root, ir: URL(fileURLWithPath: args[1]).standardizedFileURL)
        }
        try FileHandle.standardOutput.write(contentsOf: report.json())
        if report.status != "matched" { exit(1) }
    }
}
