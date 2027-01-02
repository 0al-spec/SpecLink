import Admission
import PlaybackModel

// Swift accepts both relations. The request slot specifically requires VideoResumption.
fileprivate enum PlaybackBridge {
    @MainActor
    static func resume(_ video: OntologySDK.Ref<OntologySDK.Video, String>) throws
        -> (report: Admission.PlaybackReport, request: OntologySDK.FramePresentation<String>) {
        let player = Admission.Player(apiMS: 0, media: video.id)
        let report = try player.resume()
        return (report, OntologySDK.FramePresentation<String>(
            subject: .init("renderer"),
            action: .init(positionMS: 0, video: video),
            object: .init(report.attempt)
        ))
    }

    enum Frame {
        case unobserved
        case observed(OntologySDK.FramePresentation<String>)
    }

    static func first(_ report: Admission.PlaybackReport) -> Frame {
        switch report.first {
        case .unobserved: return .unobserved
        case let .observed(media, ms):
            return .observed(OntologySDK.FramePresentation<String>(
                subject: .init("renderer"),
                action: .init(positionMS: ms, video: .init(media)),
                object: .init(report.attempt)
            ))
        }
    }
}
