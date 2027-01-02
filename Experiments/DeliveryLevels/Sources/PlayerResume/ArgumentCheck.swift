import DeliveryLevels
import Foundation

/// A standalone check in the installed product. No screen, frame decoder or runtime journal.
@MainActor
enum ArgumentCheck {
    private struct Request: Decodable {
        let build, configuration: String
        let normal, control: UUID
    }

    private struct Trial: Encodable {
        let session, operation: UUID
        let media, source: String
        let apiMS, calls, inputMS: Int

        var accepted: Bool { inputMS == 42_000 }
    }

    private struct Result: Encodable {
        let build, configuration: String
        let normal, control: Trial
    }

    static func run(_ bytes: Data) throws {
        let request = try JSONDecoder().decode(Request.self, from: bytes)
        guard let executable = Bundle.main.executableURL, request.configuration == Entry.configuration,
              try Delivery.digest(Data(contentsOf: executable)) == request.build,
              request.normal != request.control else {
            throw DeliveryError("check the selected resume artifact and independent sessions")
        }
        let normal = try exercise(.normal, session: request.normal)
        // Recover deliberately substitutes zero in bind while the API expectation stays fixed.
        let control = try exercise(.recover, session: request.control)
        guard normal.accepted, !control.accepted, control.inputMS == 0 else {
            throw DeliveryError("expected play at 42000 and rejection of the zero substitution")
        }
        let result = Result(build: request.build, configuration: Entry.configuration, normal: normal, control: control)
        try FileHandle.standardOutput.write(contentsOf: JSONEncoder().encode(result))
    }

    private static func exercise(_ mode: Mode, session: UUID) throws -> Trial {
        let player = Player(media: "clip-a", apiMS: 42_000, enabled: true, mode: mode)
        var observed: (operation: UUID, media: String, input: Int)?
        let receipt = player.resume(run: session) { slot, operation, media, _ in
            // Read the original consumer's argument while play is on the stack.
            // The last callback parameter is a separate start time, altered by B.
            if slot == .first, let input = player.entryMS {
                observed = (operation, media, input)
            }
            throw Stop.beforePresentation
        }
        guard let observed, receipt.source == "api", receipt.operation == observed.operation,
              player.calls == 1, observed.media == "clip-a", player.apiMS == 42_000 else {
            throw DeliveryError("expected one linked play call from a fresh API selection")
        }
        return Trial(session: session, operation: receipt.operation, media: observed.media, source: receipt.source,
                     apiMS: player.apiMS, calls: player.calls, inputMS: observed.input)
    }

    private enum Stop: Error { case beforePresentation }
}
