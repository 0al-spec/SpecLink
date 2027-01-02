import Admission
import Foundation
import PlaybackModel
import ScenarioProjection
import Testing

@MainActor
struct PlaybackBridgeTests {
    @Test("The linked SDK matches the reviewed playback package and both role sets")
    func generatedSDK() throws {
        let package = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ontology/package.yaml")
        let expected = try digest(readFile(package))
        #expect(OntologySDK.sourceDigest == expected)
        #expect(OntologySDK.packageID == "org.example.playback")
        #expect(OntologySDK.namespace == "playback")
        #expect(OntologySDK.version == "0.1.0")

        typealias Request = OntologySDK.VideoResumption<String>
        #expect(Request.fqid == "playback:VideoResumption")
        #expect(Request.subjectFQID == "playback:Player")
        #expect(Request.actionFQID == "playback:ResumeVideo")
        #expect(Request.objectFQID == "playback:Video")

        typealias Presentation = OntologySDK.FramePresentation<String>
        #expect(Presentation.fqid == "playback:FramePresentation")
        #expect(Presentation.subjectFQID == "playback:Renderer")
        #expect(Presentation.actionFQID == "playback:PresentFrame")
        #expect(Presentation.objectFQID == "playback:Frame")
    }

    @Test("Only the requested clip in this session can supply a known zero")
    func historyScope() throws {
        let clip = PlaybackBridge.VideoRef("clip-b")
        let zero = try PlaybackBridge.resume(clip, apiMS: 42_000, history: .current(media: clip, positionMS: 0))
        let previous = try PlaybackBridge.resume(clip, apiMS: 42_000,
                                                  history: .previousSession(media: clip, positionMS: 0))
        let other = try PlaybackBridge.resume(clip, apiMS: 42_000,
                                               history: .current(media: .init("clip-a"), positionMS: 0))

        #expect(zero.report.source == .player)
        #expect(zero.report.decision == .at(0))
        #expect(previous.report.source == .api)
        #expect(previous.report.decision == .at(42_000))
        #expect(other.report.source == .api)
        #expect(other.report.decision == .at(42_000))
        for (report, request) in [zero, previous, other] {
            #expect(request.object == clip)
            #expect(report.media == clip.id)
            #expect(request.action.session.id == report.session)
            #expect(report.entries == 1)
        }
    }

    @Test("The observed video can differ from the requested one")
    func differentVideo() throws {
        let clip = PlaybackBridge.VideoRef("clip-a")
        let (report, request) = try PlaybackBridge.resume(clip, apiMS: 42_000, mode: .wrongVideo)
        guard case let .observed(frame) = PlaybackBridge.first(report) else {
            Issue.record("Expected an observed first frame")
            return
        }
        #expect(request.object == clip)
        #expect(frame.action.video == PlaybackBridge.VideoRef("clip-b"))
        #expect(frame.action.positionMS == 42_000)
        #expect(frame.object.id == report.attempt + "/first")
        #expect(report.verdict == .violated(.media))
    }

    @Test("A later match cannot fill an earlier observation slot")
    func firstFrame() throws {
        let clip = PlaybackBridge.VideoRef("clip-a")
        let restart = try PlaybackBridge.resume(clip, apiMS: 42_000, mode: .regression)
        let lost = try PlaybackBridge.resume(clip, apiMS: 42_000, mode: .missing)
        #expect(restart.report.last == .observed(media: "clip-a", positionMS: 42_000))
        #expect(lost.report.last == restart.report.last)
        guard case let .observed(frame) = PlaybackBridge.first(restart.report),
              case .unobserved = PlaybackBridge.first(lost.report) else {
            Issue.record("Keep a zero at first distinct from a missing first observation")
            return
        }
        #expect(frame.action.positionMS == 0)
        #expect(restart.report.verdict == .violated(.position))
        #expect(lost.report.verdict == .unknown)
    }
}
