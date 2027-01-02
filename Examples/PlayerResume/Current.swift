import Admission

// Today the generated @SpecObject(ResumePosition.perform) command forwards to VideoDevice.
@main
struct Current {
    @MainActor
    static func main() throws {
        let player = Player(apiMS: 42_000, mode: .regression)
        let report = try player.resume()

        let normal = try Player(apiMS: 42_000).resume()
        let zero = PlaybackHistory.current(media: "clip-a", positionMS: 0)
        let knownZero = try Player(apiMS: 42_000, history: zero).resume()

        let paused = PlaybackHistory.current(media: "clip-a", positionMS: 42_000)
        let recovery = try Player(apiMS: 17_000, history: paused, mode: .recover).resume()
        let lost = try Player(apiMS: 42_000, mode: .missing).resume()

        try show("normal", normal)
        try show("restart", report)
        try show("known-zero", knownZero)
        try show("recovery-17", recovery)
        try show("lost", lost)

        guard normal.verdict == .met, report.verdict == .violated(.position),
              knownZero.verdict == .met, recovery.verdict == .met, lost.verdict == .unknown else {
            throw Mismatch.outcome
        }
    }

    private static func show(_ name: String, _ report: PlaybackReport) throws {
        guard report.entries == 1, report.commands == 1, report.receipt == .sent(true),
              report.media == "clip-a", report.expectedSource == report.source,
              case let .at(decision) = report.decision, decision == report.expectedMS,
              case let .at(input) = report.input,
              report.readings.allSatisfy({ $0.scope == report.attempt && $0.media == report.media }) else {
            throw Mismatch.command(name)
        }
        let first: String
        switch report.first {
        case .unobserved: first = "unknown"
        case let .observed(_, ms): first = String(ms)
        }
        // report.last can also be the first frame. Select by slot to identify a later one.
        let later = report.readings.first { $0.slot == .later }.map { String($0.positionMS) } ?? "none"
        print("case=\(name) source=\(report.source.rawValue) unit=ms expected=\(report.expectedMS)",
              "decision=\(decision) input=\(input) first=\(first) later=\(later)",
              "transfer=\(report.transfer) verdict=\(report.verdict.status)")
    }

    private enum Mismatch: Error { case command(String), outcome }
}
