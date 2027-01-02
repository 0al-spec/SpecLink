import Admission
import Foundation

// The model assigns each local Player a handle and uses one local renderer.
// Admission supplies the session and attempt identities after the call.
package enum PlaybackBridge {
    package typealias VideoRef = OntologySDK.Ref<OntologySDK.Video, String>

    package enum History {
        case unknown
        case current(media: VideoRef, positionMS: Int)
        case previousSession(media: VideoRef, positionMS: Int)

        var value: PlaybackHistory {
            switch self {
            case .unknown: .unknown
            case let .current(media, ms): .current(media: media.id, positionMS: ms)
            case let .previousSession(media, ms): .previousSession(media: media.id, positionMS: ms)
            }
        }
    }

    @MainActor
    package static func resume(
        _ video: VideoRef, apiMS: Int, history: History = .unknown, mode: PlaybackMode = .normal
    ) throws -> (report: Admission.PlaybackReport, request: OntologySDK.VideoResumption<String>) {
        let player = Admission.Player(apiMS: apiMS, media: video.id, history: history.value, mode: mode)
        let subject = OntologySDK.Ref<OntologySDK.Player, String>(UUID().uuidString)
        let report = try player.resume()
        let session = OntologySDK.Ref<OntologySDK.Session, String>(report.session)
        let request = OntologySDK.VideoResumption<String>(
            subject: subject,
            action: .init(session: session),
            object: video
        )
        return (report, request)
    }

    package enum FirstFrame {
        case unobserved
        case observed(OntologySDK.FramePresentation<String>)
    }

    package static func first(_ report: Admission.PlaybackReport) -> FirstFrame {
        switch report.first {
        case .unobserved:
            return .unobserved
        case let .observed(media, ms):
            return .observed(OntologySDK.FramePresentation<String>(
                subject: .init("local-renderer"),
                action: .init(positionMS: ms, video: .init(media)),
                object: .init(report.attempt + "/first")
            ))
        }
    }
}
