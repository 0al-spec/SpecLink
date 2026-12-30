import Admission

// The resume binding in Experiments/OutcomeGeneration links the command marked
// @SpecObject(ResumePosition.perform) to the generated, checked Player.resume().
// This public Admission client uses the local playback model. Its reports name
// the criterion. The test target binds scenarios to individual checks.
@main
struct Current {
    @MainActor
    static func main() throws {
        let player = Player(apiMS: 42_000)
        let normal = try player.resume()

        let broken = Player(apiMS: 42_000, mode: .regression)
        let regression = try broken.resume()

        try compare(normal, regression)
    }

    // The example checks its two fixtures. Each call already supplied its verdict.
    private static func compare(_ normal: PlaybackReport, _ regression: PlaybackReport) throws {
        print("Local model: decision → play input → first frame (seconds)")
        print(normal.criterion)
        for (name, report) in [("Normal", normal), ("Regression", regression)] {
            guard case let .at(decision) = report.decision,
                  case let .at(input) = report.input,
                  case let .observed(media, first) = report.first else {
                throw ExampleError.missingObservation
            }
            print("\(name): \(decision / 1000) → \(input / 1000) → \(first / 1000)",
                  "· \(media) · \(report.receipt) · \(report.verdict.status)")
            guard report.criterion == "player.resume.preserves-position",
                  report.expectedMS == 42_000, decision == 42_000, input == 42_000,
                  report.receipt == .sent(true) else { throw ExampleError.unexpectedCommand }
        }

        guard normal.first == .observed(media: "clip-a", positionMS: 42_000), normal.verdict == .met,
              regression.first == .observed(media: "clip-a", positionMS: 0),
              regression.verdict == .violated(.position),
              regression.last == normal.first else { throw ExampleError.unexpectedOutcome }
    }

    private enum ExampleError: Error { case missingObservation, unexpectedCommand, unexpectedOutcome }
}
