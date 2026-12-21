import CatalogModel
import Foundation
@testable import SpecEvidence
import Testing

@Test
func staleRequiresAPositiveRefusalAndRetainedEmptyBytes() throws {
    let state = String(repeating: "a", count: 64)
    let changed = String(repeating: "b", count: 64)
    let end = PromptRelease.Terminal(exit_code: 2, stderr: "Dry-run selection failed: stale_preview\n",
                                     final_state_sha256: changed)
    func findings(_ file: Data?, declared: Data, disposition: String = "stale_preview") -> [UseFinding] {
        let record = UseComparison([
            "disposition": disposition, "exit_code": "2", "final_state_sha256": changed,
            "stdout_bytes": String(declared.count),
            "stdout_sha256": String(Catalog.sha256(declared).dropFirst(7))
        ], .output, sequence: 3)
        return PromptRelease(initialState: state, terminal: end, stdout: file).assess(record)
    }
    #expect(findings(Data(), declared: Data()).map(\.reason) == [.staleRefusal])
    #expect(findings(nil, declared: Data()).map(\.reason) == [.missingFile])
    #expect(findings(Data(), declared: Data(), disposition: "emitted").map(\.reason) == [.mismatch])
    let leak = Data("private output".utf8)
    let leaked = findings(leak, declared: leak)
    #expect(leaked.first?.reason == .leakedOutput)
    #expect(!leaked.contains { $0.reason == .staleRefusal })
    let gap = findings(nil, declared: leak)
    #expect(gap.contains { $0.reason == .missingFile } && gap.contains { $0.reason == .mismatch })
    let missing = PromptRelease(initialState: state, terminal: nil, stdout: Data()).assess(nil)
    #expect(missing.map(\.reason) == [.missingFile])
    #expect(!String(decoding: try JSONEncoder().encode(leaked), as: UTF8.self).contains("private output"))
}
