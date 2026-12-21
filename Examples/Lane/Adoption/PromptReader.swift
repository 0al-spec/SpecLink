import Foundation
import SpecEvidence

/// Standalone review executable. The application supplies the expected task separately.
@main
struct PromptReader {
    static func main() {
        do {
            let arguments = CommandLine.arguments.dropFirst()
            if arguments.first == "--next-action" {
                let report = try review(Array(arguments.dropFirst()))
                print(report.respond(using: NextAction()))
                return
            }
            let report = try review(Array(arguments))
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        } catch {
            FileHandle.standardError.write(Data("Cannot verify the supplied capture.\n".utf8))
            exit(1)
        }
    }

    static func review(_ paths: [String]) throws -> UseReport {
        guard paths.count >= 7 else { throw CocoaError(.fileReadInvalidFileName) }
        let files = paths.map { URL(fileURLWithPath: $0) }
        let task = try JSONDecoder().decode(SupervisorTask.self, from: Data(contentsOf: files[3]))
        return try UseVerifier.supervisor(
            task: task, passport: Data(contentsOf: files[0]), usePlan: Data(contentsOf: files[1]),
            environment: Data(contentsOf: files[2]), request: Data(contentsOf: files[4]),
            observations: { try files.dropFirst(7).map { try Data(contentsOf: $0) } },
            terminal: { try EvidenceFile(contentsOf: files[5]) },
            stdout: { try EvidenceFile(contentsOf: files[6]) }
        )
    }
}

/// Advice for the operator. This client never admits evidence or starts another run.
private struct NextAction: UseResponse {
    func consistent(_ report: UseReport) -> String { "review-for-admission" }
    func inconsistent(_ report: UseReport) -> String { "investigate-contradiction" }
    func missingEvidence(_ report: UseReport) -> String { "recover-evidence" }
    func stale(_ report: UseReport) -> String { "refresh-preview" }
    func unsupported(_ report: UseReport) -> String { "select-supported-profile" }
}
