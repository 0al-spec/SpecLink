import CatalogModel
import Foundation

func execute(_ arguments: [String]) throws -> Data {
    let usage = Catalog.Problem("""
        usage: ArchitectureBinding ROOT PIN.json [OBSERVATIONS.json | --compare EXPERIMENT.json |
        --evaluate EXPERIMENT.json [POLICY.json TARGET.json POLICY_DIGEST TARGET_DIGEST RUN_LINK.json RUN_LINK_DIGEST]]
        """)
    guard arguments.count >= 3 else { throw usage }
    let root = URL(fileURLWithPath: arguments[1], isDirectory: true)
    let pin = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    if arguments.dropFirst(3).first == "--evaluate" {
        guard arguments.count == 5 || arguments.count == 11 else { throw usage }
        let bytes = try Data(contentsOf: URL(fileURLWithPath: arguments[4]))
        let inputs: any PolicyReview = arguments.count == 11 ? try EvaluationInputs(
            policy: Data(contentsOf: URL(fileURLWithPath: arguments[5])),
            target: Data(contentsOf: URL(fileURLWithPath: arguments[6])),
            runLink: Data(contentsOf: URL(fileURLWithPath: arguments[9])),
            expectedPolicyDigest: arguments[7], expectedTargetDigest: arguments[8],
            expectedRunLinkDigest: arguments[10]
        ) : MissingPolicy()
        return try encoder.encode(Evaluation.evaluate(bytes, pin: pin, in: root, inputs: inputs))
    }
    let compare = arguments.count == 5 && arguments[3] == "--compare"
    guard arguments.count <= 4 || compare else { throw usage }
    let binding = try CheckedJSON.decode(Binding.self, from: pin)
    let report = try binding.check(in: root)
    if compare {
        let bytes = try Data(contentsOf: URL(fileURLWithPath: arguments[4]))
        return try encoder.encode(Experiment.compare(bytes, at: report))
    } else if arguments.count == 4 {
        let bytes = try Data(contentsOf: URL(fileURLWithPath: arguments[3]))
        let run = try CheckedJSON.decode(ObservationRun.self, from: bytes)
        return try encoder.encode(run.measure(at: report))
    } else {
        return try encoder.encode(report)
    }
}

do {
    let output = try execute(CommandLine.arguments)
    FileHandle.standardOutput.write(output + Data([10]))
} catch {
    let diagnostic = CommandLine.arguments.dropFirst(3).first == "--evaluate" ? "invalid evaluation inputs" : "\(error)"
    FileHandle.standardError.write(Data("binding refused: \(diagnostic)\n".utf8))
    exit(1)
}
