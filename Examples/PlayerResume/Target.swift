// API OPTION FOR DISCUSSION · excluded from SwiftPM. The application call stays the same.
import PlaybackModel
import SpecLink
import SpecTesting
import Testing

// Application
@MainActor
func resumeTapped(on player: Player) throws -> ResumeAttempt {
    try player.resume()
}

// Author. Use the generated vocabulary at the boundary of the selection rule.
struct Video {
    let media: OntologySDK.Ref<OntologySDK.Video, String>
    let session: OntologySDK.Ref<OntologySDK.Session, String>
    let apiMS: Int
}

protocol PlaybackHistory: Sendable {
    func startMS(for video: Video) -> Int
}

struct KnownPosition: PlaybackHistory {
    let media: OntologySDK.Ref<OntologySDK.Video, String>
    let session: OntologySDK.Ref<OntologySDK.Session, String>
    let positionMS: Int

    func startMS(for video: Video) -> Int {
        guard media == video.media, session == video.session else { return video.apiMS }
        return positionMS
    }
}

struct NoHistory: PlaybackHistory {
    func startMS(for video: Video) -> Int { video.apiMS }
}

// Author. Bind the choice to the command.
@SpecObject(ResumePosition.perform)
struct Resume {
    func callAsFunction(_ video: Video) throws -> PlaybackReceipt {
        let start = deps.history.startMS(for: video)
        return try deps.playback.play(video.media.id, atMS: start)
    }
}

// Proposed generated code. The binding supplies typed deps, Player.resume() and test keys.
// Below are two generated tests. The reviewer provides the expected clip and time
// before resume, independently of startMS. The app supplies the marked scene and
// a feed of confirmed presentations. Only the first frame of this attempt counts,
// with the same clip and a tolerance of ±500 ms inclusive.
//
// The checker awaits this attempt's observation window without blocking the UI.
// At closure, a missing first frame gives .unknown even if a later frame matches.
// What closes the window is still open for discussion.
@MainActor
@Test(.verifies(ResumePosition.scenarios.regression))
func firstFrameDespiteSuccessfulReply() async throws {
    let video = Video(media: .init("clip-a"), session: .init("today"), apiMS: 42_000)
    let expectedMS = 42_000
    let scene = try MarkedClipScene(video: video, mode: .regression)
    let player = Player(video: video, history: NoHistory(), playback: scene.transport,
                        presentations: scene.display.presentedDrawables)

    let attempt = try resumeTapped(on: player)
    let report = try await scene.report(for: attempt)

    #expect(report.expectedMS == expectedMS)
    #expect(report.decision == .at(expectedMS))
    #expect(report.input == .at(expectedMS))
    #expect(report.receipt == .sent(true))
    #expect(report.first == .observed(media: video.media.id, positionMS: 0))
    #expect(report.last == .observed(media: video.media.id, positionMS: expectedMS))
    #expect(report.verdict == .violated(.position))
}

// A known zero belongs to this clip in this session. The API still says 42 s.
@MainActor
@Test(.verifies(ResumePosition.scenarios.known))
func zeroIsARealPosition() async throws {
    let video = Video(media: .init("clip-a"), session: .init("today"), apiMS: 42_000)
    let history = KnownPosition(media: video.media, session: video.session, positionMS: 0)
    let scene = try MarkedClipScene(video: video, mode: .normal)
    let player = Player(video: video, history: history, playback: scene.transport,
                        presentations: scene.display.presentedDrawables)

    let attempt = try player.resume()
    let report = try await scene.report(for: attempt)

    #expect(report.expectedSource == .player)
    #expect(report.expectedMS == 0)
    #expect(report.decision == .at(0))
    #expect(report.input == .at(0))
    #expect(report.first == .observed(media: video.media.id, positionMS: 0))
    #expect(report.verdict == .met)
}
