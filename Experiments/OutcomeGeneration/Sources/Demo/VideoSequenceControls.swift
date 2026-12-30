import SpecLink

// Typed model only. The live journal has fixed first/later fields and cannot
// represent duplicate or out-of-order slots. Never feed this model to the wire decoder.
@MainActor
package func checkVideoSequence() throws -> Int {
    typealias Reading = EffectObservation<String, VideoEffect>
    typealias Finding = Result<OutcomeVerdict<VideoReason>, OutcomeError>
    let effect = VideoEffect(media: "clip-a", positionMS: 42_000)
    let first = Reading(scope: "video", slot: .first, value: effect)
    let later = Reading(scope: "video", slot: .later, value: effect)
    let foreignFirst = Reading(scope: "foreign", slot: .first, value: effect)
    let foreignLater = Reading(scope: "foreign", slot: .later, value: effect)
    let cases: [(enabled: Bool, readings: [Reading], expected: Finding)] = [
        (true, [first, first], .failure(.duplicateFirst)),
        (true, [later, first], .failure(.firstAfterLater)),
        (true, [foreignFirst], .failure(.scopeMismatch)),
        (true, [first, foreignLater], .failure(.scopeMismatch)),
        (false, [first], .failure(.disabledWithObservations)),
        (true, [later], .success(.unknown)),
        (false, [], .success(.unavailable))
    ]
    let target = VideoTarget(media: effect.media, expectedSource: "api", expectedMS: 42_000)
    let direct = OutcomeCheck(scope: "video", target: target, rule: VideoDevice.compare)
    for test in cases {
        let request = VideoRequest(run: "model", activation: "local", attempt: "video", build: "A",
                                   mode: "normal", media: target.media, enabled: test.enabled,
                                   apiMS: target.expectedMS, prior: nil)
        let baseline = Finding { () throws(OutcomeError) in
            try direct.check(test.readings, availability: test.enabled ? .enabled : .disabled)
        }
        precondition(baseline == test.expected)
        let device = VideoDevice(.model(test.readings))
        do {
            let report = try ResumePosition.check(request, using: device)
            precondition(Finding.success(report.verdict) == baseline && report.entries == 1)
        } catch let error as OutcomeError {
            precondition(Finding.failure(error) == baseline)
        }
        guard case .observed = device.state else { throw VideoError.state }
    }
    return cases.count
}
