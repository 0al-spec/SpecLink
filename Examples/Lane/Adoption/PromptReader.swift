import Foundation
import SpecEvidence

/// Standalone review executable. The application supplies the expected task separately.
@main
struct PromptReader {
    static func main() {
        do {
            let report = try review(Array(CommandLine.arguments.dropFirst()))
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
