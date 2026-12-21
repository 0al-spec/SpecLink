import CatalogModel
import Foundation

/// The Supervisor keeps the terminal record, publication event and exact
/// stdout separately. Only agreement of all three can establish a refusal.
struct PromptRelease {
    struct Terminal: Decodable {
        let exit_code: Int
        let stderr, final_state_sha256: String
    }

    let initialState: String
    let terminal: Terminal?
    let stdout: Data?

    func assess(_ output: UseComparison?) -> [UseFinding] {
        var issues: [UseFinding] = []
        func append(_ reason: UseFinding.Reason, _ field: String) {
            issues.append(.init(.output, 3, reason, field: field))
        }
        if stdout == nil { append(.missingFile, "stdout") }
        let refused = output?.attributes["disposition"] == "stale_preview"
        let changedState = terminal.map { $0.final_state_sha256 != initialState } ?? false
        if refused || changedState, let stdout, !stdout.isEmpty { append(.leakedOutput, "stdout") }
        guard let final = terminal else {
            append(.missingFile, "terminal.json")
            return issues
        }

        let changed = final.final_state_sha256 != initialState
        if final.exit_code != (changed ? 2 : 0) { append(.mismatch, "terminal.exit_code") }
        if final.stderr != (changed ? "Dry-run selection failed: stale_preview\n" : "") {
            append(.mismatch, "terminal.stderr")
        }
        guard var check = output else { return issues }
        check.check("final_state_sha256", final.final_state_sha256)
        check.check("exit_code", String(final.exit_code), showing: ["0", "2"])
        check.check("disposition", changed ? "stale_preview" : "emitted", showing: ["stale_preview", "emitted"])
        // The event can independently contradict a refusal even when the file is lost.
        if let bytes = changed ? Data() : stdout {
            check.check("stdout_bytes", String(bytes.count))
            check.check("stdout_sha256", String(Catalog.sha256(bytes).dropFirst(7)))
        }
        issues += check.findings
        if changed && issues.isEmpty { append(.staleRefusal, "disposition") }
        return issues
    }
}
