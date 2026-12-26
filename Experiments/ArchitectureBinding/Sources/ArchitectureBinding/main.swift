import CatalogModel
import Foundation

func execute(_ arguments: [String]) throws -> Data {
    let usage = Catalog.Problem("""
        usage: ArchitectureBinding ROOT PIN.json [[--summary] OBSERVATIONS.json | [--summary] --compare EXPERIMENT.json |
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
    let summary = arguments.dropFirst(3).first == "--summary"
    let inputs = arguments.dropFirst(summary ? 4 : 3)
    let compare = inputs.first == "--compare"
    guard !inputs.contains("--summary"), inputs.count == (compare ? 2 : 1) || (!summary && inputs.isEmpty) else {
        throw usage
    }
    let binding = try CheckedJSON.decode(Binding.self, from: pin)
    let report = try binding.check(in: root)
    guard let input = inputs.last else { return try encoder.encode(report) }
    let bytes = try Data(contentsOf: URL(fileURLWithPath: input))
    if compare {
        let comparison = try Experiment.compare(bytes, at: report)
        return try summary ? encoder.encode(ComparisonSummary(comparison)) : encoder.encode(comparison)
    }
    let observation = try CheckedJSON.decode(ObservationRun.self, from: bytes).measure(at: report)
    return try summary ? encoder.encode(ObservationSummary(observation)) : encoder.encode(observation)
}

do {
    let output = try execute(CommandLine.arguments)
    FileHandle.standardOutput.write(output + Data([10]))
} catch {
    let inputs = CommandLine.arguments.dropFirst(3)
    let diagnostic = inputs.contains("--summary") ? "invalid summary inputs" :
        inputs.first == "--evaluate" ? "invalid evaluation inputs" : "\(error)"
    FileHandle.standardError.write(Data("binding refused: \(diagnostic)\n".utf8))
    exit(1)
}
