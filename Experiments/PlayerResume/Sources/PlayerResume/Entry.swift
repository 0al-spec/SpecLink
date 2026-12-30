import Foundation

struct Prior: Decodable {
    let media: String
    let positionMS: Int?
}

struct Request: Decodable {
    let run: String
    let activation, attempt: String
    let launch: String?
    let enabled: Bool
    let media: String
    let apiMS: Int
    let prior: Prior?
    let mode: Mode
}

struct Observation: Encodable {
    enum Slot: String, Encodable { case prior, first, later }
    let slot: Slot
    let media: String
    let positionMS: Int?
    let marker: String?
    let presentedTime: Double?
    let droppedBeforePresentation: Int?
    let operation: UUID?

    init(media: String) {
        slot = .prior
        self.media = media
        (positionMS, marker, presentedTime, operation, droppedBeforePresentation) = (nil, nil, nil, nil, nil)
    }

    init(slot: Slot, operation: UUID, frame: PresentedFrame) {
        self.slot = slot
        self.operation = operation
        media = frame.media
        positionMS = frame.positionMS
        marker = frame.marker
        presentedTime = frame.presentedTime
        droppedBeforePresentation = frame.droppedBeforePresentation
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
    let launch: String?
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
    let later: Observation?
    let firstError, laterError: String?
    let handoff: String?
    let calls: Int
    let entryMS: Int?

    enum InputError: Error { case outsideFixture }

    @MainActor
    static func main() {
        do {
            try execute()
        } catch {
            let category = error is DecodingError ? "invalidRequest" : String(describing: error)
            FileHandle.standardError.write(Data("PlayerResume: \(category)\n".utf8))
            exit(1)
        }
    }

    @MainActor
    static func execute() throws {
        let session = UUID()
        let input = try JSONDecoder().decode(Request.self, from: FileHandle.standardInput.readDataToEndOfFile())
        guard let run = UUID(uuidString: input.run), ["clip-a", "clip-b"].contains(input.media),
              (0...60_000).contains(input.apiMS) else {
            throw InputError.outsideFixture
        }
        let player = Player(media: input.media, apiMS: input.apiMS, enabled: input.enabled, mode: input.mode)
        let prior = try input.prior.map(player.pause)
        var frame, later: Observation?
        let receipt = player.resume(run: run) { slot, operation, media, start in
            let shown = try Presentation.shared.present(media: media, startMS: start)
            switch slot {
            case .first:
                if input.mode != .missing { frame = Observation(slot: .first, operation: operation, frame: shown) }
            case .later:
                later = Observation(slot: .later, operation: operation, frame: shown)
            }
        }
        let entry = Entry(
            session: session, run: input.run, activation: input.activation, attempt: input.attempt,
            launch: input.launch,
            enabled: input.enabled, media: input.media, apiMS: input.apiMS,
            prior: prior, mode: input.mode, operation: receipt.operation, source: receipt.source,
            samples: receipt.samples, frame: frame, later: later,
            firstError: player.firstError, laterError: player.laterError, handoff: receipt.handoff,
            calls: player.calls, entryMS: player.entryMS
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        FileHandle.standardOutput.write(try encoder.encode(entry))
    }
}
