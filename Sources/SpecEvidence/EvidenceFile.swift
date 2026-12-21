import Foundation

/// One side file of a Supervisor run, captured in memory or known to be missing.
///
/// A retained empty file contributes an artifact and can corroborate a refusal.
/// A missing file contributes a gap. Both can be supplied by custom readers.
public struct EvidenceFile: Sendable {
    let contents: any FileContents

    private init(_ contents: any FileContents) {
        self.contents = contents
    }

    /// Creates evidence from the exact bytes retained by the caller, including zero bytes.
    public static func retained(_ bytes: Data) -> Self {
        Self(RetainedFile(bytes: bytes))
    }

    /// The capture has no file for this role.
    public static let missing = Self(MissingFile())

    /// Reads a local file once, treating only a missing file as a gap.
    ///
    /// Pass this initializer inside the verifier's reader to defer access until validation.
    /// - Throws: A non-file URL or a read error other than file absence.
    public init(contentsOf url: URL) throws {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        do {
            self = .retained(try Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            self = .missing
        }
    }
}

/// The verifier assigns the role and computes identities from the same capture.
protocol FileContents: Sendable {
    var output: any PromptOutput { get }
    func terminal(initialState: String) throws -> any PromptRelease
    func artifacts(named name: String) -> [UseArtifact]
}

private struct RetainedFile: FileContents {
    let bytes: Data

    var output: any PromptOutput { RetainedOutput(bytes: bytes) }

    func terminal(initialState: String) throws -> any PromptRelease {
        try RecordedTerminal(bytes, initialState: initialState)
    }

    func artifacts(named name: String) -> [UseArtifact] {
        [UseArtifact(name, bytes)]
    }
}

private struct MissingFile: FileContents {
    var output: any PromptOutput { MissingOutput() }
    func terminal(initialState: String) -> any PromptRelease { MissingTerminal() }
    func artifacts(named name: String) -> [UseArtifact] { [] }
}
