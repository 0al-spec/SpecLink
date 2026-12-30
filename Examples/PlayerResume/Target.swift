// DESIGN ONLY · excluded from SwiftPM. The scenario key, policy-to-player
// wiring and display fixture are proposed. See Current.swift for today's API.
import SpecLink
import SpecTesting
import Testing

// Author's rule. A known position of zero beats the saved API position.
struct Video {
    let media, session: String
    let apiMS: Int
}

protocol PlaybackHistory: Sendable {
    func startMS(for video: Video) -> Int
}

struct KnownPosition: PlaybackHistory {
    let media, session: String
    let positionMS: Int

    func startMS(for video: Video) -> Int {
        guard media == video.media, session == video.session else { return video.apiMS }
        return positionMS
    }
}

struct NoHistory: PlaybackHistory {
    func startMS(for video: Video) -> Int { video.apiMS }
}

// ResumePosition.perform implements player.resume.preserves-position.
// The author can read session history and send play. Only the checker sees the display.
@SpecObject(ResumePosition.perform)
struct Resume {
    func callAsFunction(_ video: Video) throws -> PlaybackReceipt {
        let start = deps.history.startMS(for: video)
        return try deps.playback.play(video.media, atMS: start)
    }
}

// Application. The player is configured once.
@MainActor
func resumeTapped(on player: Player) throws -> PlaybackReport {
    try player.resume()
}

// Proposed test. The planned regression key links SPECLINK-RESUME-0052-REGRESSION
// to ResumePosition.outcome. Fix 42 s before play, independently of startMS.
// The observer reads the clip and timestamp from the first confirmed drawable
// of this attempt. The rule requires the same clip within ±500 ms inclusive.
@MainActor
@Test(.verifies(ResumePosition.scenarios.regression))
func firstFrameDespiteSuccessfulReply() throws {
    let video = Video(media: "clip-a", session: "today", apiMS: 42_000)
    let scene = try MarkedClipScene(video: video, mode: .regression)
    let player = Player(video: video, history: NoHistory(), playback: scene.transport,
                        presentations: scene.display.presentedDrawables)

    let report = try resumeTapped(on: player)

    #expect(report.expectedMS == 42_000)
    #expect(report.decision == .at(42_000))
    #expect(report.input == .at(42_000))
    #expect(report.receipt == .sent(true))
    #expect(report.first == .observed(media: "clip-a", positionMS: 0))
    #expect(report.last == .observed(media: "clip-a", positionMS: 42_000))
    #expect(report.verdict == .violated(.position))
}
