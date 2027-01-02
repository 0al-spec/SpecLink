import Admission
import PlaybackModel

@main
struct Current {
    @MainActor
    static func main() throws {
        let clip = PlaybackBridge.VideoRef("clip-a")
        let normal = try PlaybackBridge.resume(clip, apiMS: 42_000)
        let restart = try PlaybackBridge.resume(clip, apiMS: 42_000, mode: .regression)
        let zero = try PlaybackBridge.resume(clip, apiMS: 42_000, history: .current(media: clip, positionMS: 0))
        let recovery = try PlaybackBridge.resume(clip, apiMS: 17_000,
                                                 history: .current(media: clip, positionMS: 42_000), mode: .recover)
        let lost = try PlaybackBridge.resume(clip, apiMS: 42_000, mode: .missing)

        try show("normal", normal)
        try show("restart", restart)
        try show("known-zero", zero)
        try show("recovery-17", recovery)
        try show("lost", lost)

        guard normal.report.verdict == .met, restart.report.verdict == .violated(.position),
              zero.report.verdict == .met, recovery.report.verdict == .met, lost.report.verdict == .unknown else {
            throw Mismatch.outcome
        }
    }

    private static func show(
        _ name: String, _ attempt: (report: PlaybackReport, request: OntologySDK.VideoResumption<String>)
    ) throws {
        let (report, request) = attempt
        guard report.entries == 1, report.commands == 1, report.receipt == .sent(true),
              request.object.id == report.media, request.action.session.id == report.session,
              report.expectedSource == report.source,
              case let .at(decision) = report.decision, decision == report.expectedMS,
              case let .at(input) = report.input,
              report.readings.allSatisfy({ $0.scope == report.attempt && $0.media == report.media }) else {
            throw Mismatch.command(name)
        }
        let first: String
        switch PlaybackBridge.first(report) {
        case .unobserved:
            first = "unknown"
        case let .observed(frame):
            guard frame.action.video == request.object else { throw Mismatch.command(name) }
            first = String(frame.action.positionMS)
        }
        // report.last can also be the first frame. Select by slot to identify a later one.
        let later = report.readings.first { $0.slot == .later }.map { String($0.positionMS) } ?? "none"
        print("case=\(name) source=\(report.source.rawValue) unit=ms expected=\(report.expectedMS)",
              "decision=\(decision) input=\(input) first=\(first) later=\(later)",
              "transfer=\(report.transfer) verdict=\(report.verdict.status)")
    }

    private enum Mismatch: Error { case command(String), outcome }
}
