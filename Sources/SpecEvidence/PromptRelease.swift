import CatalogModel
import Foundation

/// A terminal record and a linked publication are independent evidence.
/// The journal already reports a missing or broken link.
protocol PromptRelease {
    func withoutPublication(_ stdout: any PromptOutput) -> [UseFinding]
    func assess(_ publication: UseComparison, stdout: any PromptOutput, for task: SupervisorTask) -> [UseFinding]
}

struct RecordedTerminal: PromptRelease {
    private struct Record: Decodable {
        let exit_code: Int
        let stderr, final_state_sha256: String
    }

    private let record: Record
    private let stateChanged: Bool

    init(_ data: Data, initialState: String) throws {
        record = try CheckedJSON.decode(Record.self, from: data)
        guard Catalog.isSHA256("sha256:" + record.final_state_sha256) else {
            throw Catalog.Problem("Invalid terminal state digest")
        }
        stateChanged = record.final_state_sha256 != initialState
    }

    func withoutPublication(_ stdout: any PromptOutput) -> [UseFinding] {
        stdout.findings(refusalObserved: stateChanged) + terminalFindings()
    }

    func assess(_ publication: UseComparison, stdout: any PromptOutput, for task: SupervisorTask) -> [UseFinding] {
        var check = publication
        check.check("final_state_sha256", record.final_state_sha256)
        check.check("exit_code", String(record.exit_code), showing: ["0", "2"])
        let files = stdout.findings(refusalObserved: stateChanged || check.claimsRefusal) + terminalFindings()
        if stateChanged {
            check.expectDisposition("stale_preview")
            check.expectOutput(Data())
            let issues = files + check.findings
            guard issues.isEmpty else { return issues }
            return [.init(.output, 3, .staleRefusal, field: "disposition")]
        }
        check.expectDisposition("emitted")
        stdout.verify(&check)
        return files + check.findings + stdout.compare(with: task)
    }

    private func terminalFindings() -> [UseFinding] {
        var issues: [UseFinding] = []
        if record.exit_code != (stateChanged ? 2 : 0) {
            issues.append(.init(.output, 3, .mismatch, field: "terminal.exit_code"))
        }
        if record.stderr != (stateChanged ? "Dry-run selection failed: stale_preview\n" : "") {
            issues.append(.init(.output, 3, .mismatch, field: "terminal.stderr"))
        }
        return issues
    }
}

/// A linked emission may still contradict the requested goal. It cannot
/// establish a successful release or a stale refusal on its own.
struct MissingTerminal: PromptRelease {
    private let gap = UseFinding(.output, 3, .missingFile, field: "terminal.json")

    func withoutPublication(_ stdout: any PromptOutput) -> [UseFinding] {
        stdout.findings(refusalObserved: false) + [gap]
    }

    func assess(_ publication: UseComparison, stdout: any PromptOutput, for task: SupervisorTask) -> [UseFinding] {
        var check = publication
        stdout.verify(&check)
        let issues = stdout.findings(refusalObserved: check.claimsRefusal) + [gap] + check.findings
        guard check.attributes["disposition"] == "emitted" else { return issues }
        return issues + stdout.compare(with: task)
    }
}

protocol PromptOutput {
    func findings(refusalObserved: Bool) -> [UseFinding]
    func verify(_ publication: inout UseComparison)
    func compare(with task: SupervisorTask) -> [UseFinding]
}

struct RetainedOutput: PromptOutput {
    let bytes: Data

    func findings(refusalObserved: Bool) -> [UseFinding] {
        guard refusalObserved, !bytes.isEmpty else { return [] }
        return [.init(.output, 3, .leakedOutput, field: "stdout")]
    }

    func verify(_ publication: inout UseComparison) { publication.expectOutput(bytes) }
    func compare(with task: SupervisorTask) -> [UseFinding] { task.compare(bytes) }
}

struct MissingOutput: PromptOutput {
    func findings(refusalObserved: Bool) -> [UseFinding] {
        [.init(.output, 3, .missingFile, field: "stdout")]
    }

    func verify(_ publication: inout UseComparison) {
        // A refusal promises zero bytes. That promise cannot replace the file.
        if publication.claimsRefusal { publication.expectOutput(Data()) }
    }

    func compare(with task: SupervisorTask) -> [UseFinding] { [] }
}

private extension UseComparison {
    var claimsRefusal: Bool { attributes["disposition"] == "stale_preview" }

    mutating func expectDisposition(_ value: String) {
        check("disposition", value, showing: ["stale_preview", "emitted"])
    }

    mutating func expectOutput(_ bytes: Data) {
        check("stdout_bytes", String(bytes.count))
        check("stdout_sha256", String(Catalog.sha256(bytes).dropFirst(7)))
    }
}
