import Foundation

struct Prior: Decodable {
    let media: String
    let positionMS: Int?
}

struct Request: Decodable {
    let run: String
    let activation, attempt: String
    let enabled: Bool
    let media: String
    let apiMS: Int
    let prior: Prior?
    let mode: Mode
}

struct Observation: Encodable {
    let media: String
    let positionMS: Int?
    let marker: String?
    let presentedTime: Double?
    let operation: UUID?

    init(media: String) {
        self.media = media
        (positionMS, marker, presentedTime, operation) = (nil, nil, nil, nil)
    }

    init(operation: UUID, frame: PresentedFrame) {
        self.operation = operation
        media = frame.media
        positionMS = frame.positionMS
        marker = frame.marker
        presentedTime = frame.presentedTime
    }
}

struct Receipt {
    let operation: UUID
    let source: String
    let samples: [Sample]
    let handoff: String?
}

@main
struct Entry: Encodable {
    let session: UUID
    let run: String
    let activation, attempt: String
    #if REGRESS_START
    let build = "B"
    #else
    let build = "A"
    #endif
    let enabled: Bool
    let media: String
    let apiMS: Int
    let prior: Observation?
    let mode: Mode
    let operation: UUID
    let source: String
    let samples: [Sample]
    let frame: Observation?
    let handoff: String?
    let calls: Int
    let entryMS: Int?

    enum InputError: Error { case outsideFixture }

    @MainActor
    static func main() throws {
        let session = UUID()
        let input = try JSONDecoder().decode(Request.self, from: FileHandle.standardInput.readDataToEndOfFile())
        guard let run = UUID(uuidString: input.run), ["clip-a", "clip-b"].contains(input.media),
              (0...60_000).contains(input.apiMS) else {
            throw InputError.outsideFixture
        }
        let player = Player(media: input.media, apiMS: input.apiMS, enabled: input.enabled, mode: input.mode)
        let prior = try input.prior.map(player.pause)
        var frame: Observation?
        let receipt = try player.resume(run: run) { operation, media, start in
            let first = try Presentation.shared.present(media: media, startMS: start)
            if input.mode != .missing {
                frame = Observation(operation: operation, frame: first)
            }
        }
        let entry = Entry(
            session: session, run: input.run, activation: input.activation, attempt: input.attempt,
            enabled: input.enabled, media: input.media, apiMS: input.apiMS,
            prior: prior, mode: input.mode, operation: receipt.operation, source: receipt.source,
            samples: receipt.samples, frame: frame, handoff: receipt.handoff,
            calls: player.calls, entryMS: player.entryMS
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        FileHandle.standardOutput.write(try encoder.encode(entry))
    }
}
