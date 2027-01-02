import AppKit
import DeliveryLevels

// The original Player's pause API also needs a prior position and its observation.
// This pilot starts a fresh session with no prior frame.
struct Prior {
    let media: String
    let positionMS: Int?
}

struct Observation {
    enum Slot { case prior }
    let media: String
    let frame: PresentedFrame?
    let operation: UUID?

    init(media: String) {
        self.media = media
        (frame, operation) = (nil, nil)
    }

    init(slot: Slot, operation: UUID, frame: PresentedFrame) {
        self.media = frame.media
        self.operation = operation
        self.frame = frame
    }
}

struct Receipt {
    let operation: UUID
    let source: String
    let samples: [Sample]
    let handoff: String?
}

private typealias Witness = DeliveryLevels.Observation

// Player creates its operation inside resume(). Hold the pre-call timestamps
// locally until the callback and the closed trace agree on that invocation.
private struct Capture {
    let at = Int64(Date.now.timeIntervalSince1970 * 1_000)
    let kind: Witness.Kind
    let frame: PresentedFrame?
    let command: Int?

    init(_ kind: Witness.Kind, frame: PresentedFrame? = nil, command: Int? = nil) {
        self.kind = kind
        self.frame = frame
        self.command = command
    }

    func bind(_ scope: Scope, operation: String, media: String, selection: Int?) -> Witness {
        let position = kind == .execution ? selection : command
        return Witness(scope: scope, operation: operation, at: at, kind: kind,
                       media: position == nil ? frame?.media : media,
                       positionMS: position ?? frame?.positionMS,
                       marker: frame?.marker, presentedTime: frame?.presentedTime)
    }
}

@main
struct Entry {
    #if REGRESS_START
    static let configuration = "B"
    #else
    static let configuration = "A"
    #endif

    @MainActor
    static func main() {
        do {
            let bytes = FileHandle.standardInput.readDataToEndOfFile()
            if CommandLine.arguments.dropFirst().elementsEqual(["--verify-resume-argument"]) {
                try ArgumentCheck.run(bytes)
                return
            }
            let attempt = try JSONDecoder().decode(Attempt.self, from: bytes)
            let result = try capture(attempt)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            FileHandle.standardOutput.write(try encoder.encode(result))
        } catch {
            FileHandle.standardError.write(Data("PlayerResume: \(error)\n".utf8))
            exit(1)
        }
    }

    @MainActor
    static func capture(_ attempt: Attempt) throws -> Run {
        let scope = attempt.scope
        guard let binary = Bundle.main.executableURL,
              try Delivery.digest(Data(contentsOf: binary)) == scope.build,
              scope.configuration == configuration, attempt.mode == Mode.normal.rawValue,
              ["clip-a", "clip-b"].contains(attempt.media), (0...60_000).contains(attempt.apiMS) else {
            throw DeliveryError("Mismatched pilot build, configuration or playback input")
        }
        let session = UUID()
        let attemptID = UUID()
        _ = Presentation.shared
        var captures = [Capture(.launch)]
        let player = Player(media: attempt.media, apiMS: attempt.apiMS, enabled: scope.enabled, mode: .normal)
        captures.append(Capture(.flag))

        let engine = Engine()
        var playback: UUID?
        func resume() -> Receipt {
            player.resume(run: session) { slot, operation, media, start in
                if slot == .first {
                    guard playback == nil, let input = player.entryMS else { throw DeliveryError("Unexpected play") }
                    playback = operation
                    captures.append(Capture(.execution))
                    captures.append(Capture(.command, command: input))
                }
                guard playback == operation else { throw DeliveryError("Foreign frame operation") }
                let frame = try engine.present(media: media, startMS: start) { state in
                    if slot == .first { captures.append(Capture(state)) }
                }
                captures.append(Capture(slot == .first ? .first : .later, frame: frame))
            }
        }
        // Off still exercises the actual feature guard, with zero play calls.
        let result = player.enabled
            ? try Exposure.invoke(onExposure: { captures.append(Capture(.exposure)) }, resume: resume)
            : .invoked(resume())
        let operation: String
        let selection: Int?
        switch result {
        case let .invoked(receipt):
            try validate(receipt, player: player, playback: playback)
            operation = receipt.operation.uuidString
            selection = receipt.samples.first.map { Int($0.code) }
        case .notObserved:
            guard player.enabled, player.calls == 0, player.entryMS == nil, playback == nil,
                  captures.map(\.kind) == [.launch, .flag] else {
                throw DeliveryError("Unobserved control produced playback")
            }
            // No click means no operation receipt. Scope only the launch
            // and flag witnesses to the ID issued before this attempt.
            operation = attemptID.uuidString
            selection = nil
        }
        return Run(scope: scope, session: session.uuidString, operation: operation,
                   observations: captures.map { $0.bind(scope, operation: operation, media: player.media,
                                                       selection: selection) })
    }

    @MainActor
    private static func validate(_ receipt: Receipt, player: Player, playback: UUID?) throws {
        if !player.enabled {
            guard receipt.source == "disabled", player.calls == 0, playback == nil,
                  receipt.samples.isEmpty, receipt.handoff == nil, player.entryMS == nil else {
                throw DeliveryError("Disabled player produced playback")
            }
            return
        }

        let samples = receipt.samples
        guard player.calls == 1, playback == receipt.operation, receipt.source == "api", receipt.handoff == "linked",
              samples.map(\.point) == ["decision", "input", "output"],
              Set(samples.map(\.event)).count == 3, Int(samples[1].code) == player.entryMS else {
            throw DeliveryError("Incomplete resume handoff")
        }
        var previous: UUID?
        for sample in samples {
            guard sample.operation == receipt.operation, sample.call == samples[0].call, sample.after == previous else {
                throw DeliveryError("Unlinked resume sample")
            }
            previous = sample.event
        }
    }
}
