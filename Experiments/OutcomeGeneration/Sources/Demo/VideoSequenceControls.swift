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
    let cases: [(mode: PlaybackMode, readings: [Reading], expected: Finding)] = [
        (.duplicateFirst, [first, first], .failure(.duplicateFirst)),
        (.reversed, [later, first], .failure(.firstAfterLater)),
        (.foreignFirst, [foreignFirst], .failure(.scopeMismatch)),
        (.foreignLater, [first, foreignLater], .failure(.scopeMismatch)),
        (.disabledWithReading, [first], .failure(.disabledWithObservations)),
        (.missing, [later], .success(.unknown)),
        (.disabled, [], .success(.unavailable))
    ]
    let target = VideoTarget(media: effect.media, expectedSource: "api", expectedMS: 42_000)
    let direct = OutcomeCheck(scope: "video", target: target, rule: VideoDevice.compare)
    for test in cases {
        let available: OutcomeAvailability = test.mode == .disabled || test.mode == .disabledWithReading ? .disabled : .enabled
        let baseline = Result { () throws(OutcomeError) in try direct.check(test.readings, availability: available) }
        precondition(baseline == test.expected)
        let player = Player(apiMS: 42_000, mode: test.mode)
        do {
            let report = try player.resume()
            precondition(Finding.success(report.verdict) == baseline && report.entries == 1)
        } catch let error as OutcomeError {
            precondition(Finding.failure(error) == baseline)
        }
    }
    return cases.count
}
