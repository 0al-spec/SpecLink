import Foundation
import Testing
@testable import DeliveryLevels

struct DeliveryLevelsTests {
    private struct Sample {
        let passport: Data
        let policy: Data
        let scope: Scope
        let operation = UUID().uuidString
        let media = "clip-a"

        init(enabled: Bool = true, excluded: Bool = false, configuration: String = "A",
             rollout: String = UUID().uuidString) throws {
            let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            passport = try Data(contentsOf: package.deletingLastPathComponent().appendingPathComponent("PlayerResume/passport.json"))
            let rawPolicy = try Data(contentsOf: package.appendingPathComponent("policy.json"))
            if excluded {
                let baseline = try Delivery.read(Policy.self, from: rawPolicy)
                let exception = Policy(id: baseline.id, exposure: .excluded, L5: baseline.L5, L7: baseline.L7,
                                       L8: baseline.L8, toleranceMS: baseline.toleranceMS)
                policy = try JSONEncoder().encode(exception)
            } else { policy = rawPolicy }
            scope = Scope(environment: "isolated", channel: "pilot", activation: UUID().uuidString,
                          feature: "feature.player.resume", version: "0.1.1", source: String(repeating: "a", count: 40),
                          build: "sha256:" + String(repeating: configuration == "A" ? "b" : "c", count: 64), configuration: configuration,
                          audience: "local", flag: "resume", rollout: rollout, enabled: enabled)
        }

        func frame(_ kind: Observation.Kind, at position: Int, clip: String = "clip-a") -> Observation {
            let marker = ((clip == "clip-a" ? 42 : 21) << 10) | (position / 100)
            return Observation(scope: scope, operation: operation, at: 110, kind: kind, media: clip,
                               positionMS: position, marker: String(("0" + String(marker, radix: 2)).suffix(16)), presentedTime: kind == .first ? 1 : 2)
        }

        func make(_ kinds: [Observation.Kind]) -> [Observation] {
            kinds.map { kind in
                if kind == .execution || kind == .command {
                    return Observation(scope: scope, operation: operation, at: 110, kind: kind, media: media, positionMS: 42_000)
                }
                return Observation(scope: scope, operation: operation, at: 110, kind: kind)
            }
        }

        var build: Projection.Build {
            let flags = scope.configuration == "A" ? ["-c", "release"] : ["-c", "release", "-Xswiftc", "-DREGRESS_START"]
            return .init(source: scope.source, build: scope.build, configuration: scope.configuration, flags: flags)
        }

        func data(_ events: [Observation]?) throws -> Data {
            let row = Projection.Activation(
                scope: scope, start: 100, end: nil, release: .init(scope: scope, at: 100, transformation: "none", installed: scope.build),
                attempt: Attempt(scope: scope, media: media, apiMS: 42_000, mode: "normal"),
                run: events.map { Run(scope: scope, session: UUID().uuidString, operation: operation, observations: $0) }
            )
            let model = Projection(schemaVersion: 1, passportDigest: Delivery.digest(passport), policyDigest: Delivery.digest(policy),
                                   builds: [build], activations: [row])
            return try JSONEncoder().encode(model)
        }

        func evaluate(_ events: [Observation]?) throws -> [Report.Criterion] {
            let report = try Delivery.evaluate(projection: data(events), passport: passport, policy: policy)
            return try #require(report.activations.first?.criteria)
        }

        var path: [Observation] { make([.launch, .flag, .exposure, .execution, .command]) }
    }

    @Test func releaseAndInventory() throws {
        let sample = try Sample()
        let rows = try sample.evaluate(nil)
        #expect(rows.count == 2)
        #expect(rows.first?.matched == ["L0", "L1", "L2", "L3"])
        #expect(rows.first?.levels[3].state == .pilotAnalogue)
        #expect(rows.first?.firstGap == "L4")
        #expect(rows.last?.id == "player.resume.handles-expired-token")
        #expect(rows.last?.matched == ["L0"])
        #expect(rows.last?.firstGap == "L1")
    }

    @Test func exposurePolicyAndLaterWitnesses() throws {
        for excluded in [false, true] {
            let sample = try Sample(excluded: excluded)
            let events = sample.path.filter { $0.kind != .exposure } + sample.make([.enginePlaying]) +
                [sample.frame(.first, at: 42_000)]
            let row = try #require(sample.evaluate(events).first)
            #expect(row.levels[5].state == (excluded ? .inapplicable : .unknown))
            #expect(row.firstGap == (excluded ? nil : "L5"))
            #expect(row.matched.last == (excluded ? "L8" : "L4"))
            #expect(!row.matched.contains("L5"))
            #expect(row.outcome == .matched)
            #expect(row.levels.suffix(3).allSatisfy { $0.state == .matched })
        }
    }

    @Test func disabledAndFailedHaveDifferentMeanings() throws {
        let off = try Sample(enabled: false)
        let unavailable = try #require(off.evaluate(off.make([.launch, .flag])).first)
        #expect(unavailable.availability == .unavailable && unavailable.outcome == .notEvaluated)
        let on = try Sample()
        let command = try #require(on.evaluate(on.path).first)
        #expect(command.firstGap == "L7" && command.levels[7].state == .unknown)
        let failed = try #require(on.evaluate(on.path + on.make([.engineFailed])).first)
        #expect(failed.firstGap == "L7" && failed.levels[7].state == .violated)
        let afterFailure = try #require(on.evaluate(on.path + on.make([.engineFailed]) + [on.frame(.first, at: 42_000)]).first)
        #expect(afterFailure.firstGap == "L7" && afterFailure.outcome == .matched && afterFailure.matched.last == "L6")
        let missing = try #require(on.evaluate(on.path + on.make([.enginePlaying]) + [on.frame(.later, at: 42_000)]).first)
        #expect(missing.firstGap == "L8" && missing.outcome == .unknown)
    }

    @Test func firstFrameIsDecisive() throws {
        let sample = try Sample()
        for (ms, video, expected) in [(41_400, "clip-a", false), (41_500, "clip-a", true),
                                      (42_500, "clip-a", true), (42_600, "clip-a", false),
                                      (42_000, "clip-b", false), (0, "clip-a", false)] {
            let events = sample.path + sample.make([.enginePlaying]) +
                [sample.frame(.first, at: ms, clip: video), sample.frame(.later, at: 42_000)]
            let row = try #require(sample.evaluate(events).first)
            #expect(row.outcome == (expected ? .matched : .violated))
            #expect(row.matched.last == (expected ? "L8" : "L7"))
        }
    }

    @Test func chronologyEvenWhenCallbacksShareMilliseconds() throws {
        let sample = try Sample()
        let events = sample.path + sample.make([.enginePlaying]) +
            [sample.frame(.first, at: 0), sample.frame(.later, at: 42_000)]
        #expect(Set(events.map(\.at)).count == 1)
        for (earlier, later) in [(6, 7), (3, 4), (2, 6)] {
            var reversed = events
            reversed.swapAt(earlier, later)
            #expect(throws: DeliveryError.self) { try sample.evaluate(reversed) }
        }
        #expect(throws: DeliveryError.self) { try sample.evaluate(events.filter { $0.kind != .flag }) }
        let noExecution = try #require(sample.evaluate(events.filter { $0.kind != .execution }).first)
        #expect(noExecution.firstGap == "L6" && noExecution.levels[7].state == .matched)
        let result = try #require(sample.evaluate(events.filter { $0.kind != .first }).first)
        #expect(result.firstGap == "L8" && result.outcome == .unknown)
    }

    @Test func rollbackReusesTheArtifactOnly() throws {
        let a1 = try Sample()
        let b1 = try Sample(configuration: "B", rollout: a1.scope.rollout)
        let a2 = try Sample(rollout: a1.scope.rollout)
        func row(_ sample: Sample, _ start: Int64, _ end: Int64?, _ first: Int?) -> Projection.Activation {
            let events = sample.path + sample.make([.enginePlaying]) + (first.map { [sample.frame(.first, at: $0)] } ?? [])
            let witnesses = events.map {
                Observation(scope: $0.scope, operation: $0.operation, at: start + 1, kind: $0.kind,
                            media: $0.media, positionMS: $0.positionMS, marker: $0.marker, presentedTime: $0.presentedTime)
            }
            return .init(scope: sample.scope, start: start, end: end,
                         release: .init(scope: sample.scope, at: start, transformation: "none", installed: sample.scope.build),
                         attempt: Attempt(scope: sample.scope, media: sample.media, apiMS: 42_000, mode: "normal"),
                         run: Run(scope: sample.scope, session: UUID().uuidString, operation: sample.operation, observations: witnesses))
        }
        func replay(_ rows: [Projection.Activation], _ other: Projection.Build) throws -> Report {
            let history = Projection(schemaVersion: 1, passportDigest: Delivery.digest(a1.passport),
                                     policyDigest: Delivery.digest(a1.policy), builds: [a1.build, other], activations: rows)
            return try Delivery.evaluate(projection: JSONEncoder().encode(history), passport: a1.passport, policy: a1.policy)
        }
        let prior = [row(a1, 100, 200, 42_000), row(b1, 200, 300, 0)]
        let current = row(a2, 300, nil, 42_000)
        let history = prior + [current]
        let report = try replay(history, b1.build)
        #expect(report.activations.map { $0.criteria[0].outcome } == [.matched, .violated, .matched])
        #expect(report.activations.last?.operation == a2.operation)
        let incomplete = try replay(prior + [row(a2, 300, nil, nil)], b1.build)
        #expect(incomplete.activations.last?.criteria[0].firstGap == "L8")
        let stale = row(a1, 300, nil, 42_000)
        #expect(throws: DeliveryError.self) { try replay(prior + [stale], b1.build) }
        #expect(report.activations.map(\.flags) == [a1.build.flags, b1.build.flags, a1.build.flags])
        let swapped = Projection.Build(source: b1.scope.source, build: b1.scope.build, configuration: "B", flags: a1.build.flags)
        #expect(throws: DeliveryError.self) { try replay(history, swapped) }
        let unrelated = Projection.Build(source: String(repeating: "f", count: 40), build: b1.scope.build,
                                         configuration: "B", flags: b1.build.flags)
        #expect(throws: DeliveryError.self) { try replay(history, unrelated) }
    }

    @Test func crossedAndUnapprovedData() throws {
        let sample = try Sample()
        let other = try Sample()
        let stale = Observation(scope: sample.scope, operation: sample.operation, at: 99, kind: .launch)
        let foreign = Observation(scope: sample.scope, operation: other.operation, at: 110, kind: .execution)
        let badReadback = Observation(scope: sample.scope, operation: sample.operation, at: 110,
                                      kind: .first, media: sample.media, positionMS: 42_000, marker: "0", presentedTime: 1)
        for events in [[stale], [foreign], other.path, sample.path + [badReadback],
                       sample.make([.enginePlaying, .engineFailed]), sample.make([.exposure, .exposure])] {
            #expect(throws: DeliveryError.self) { try sample.evaluate(events) }
        }
        let input = try sample.data(sample.path)
        let changedPolicy = sample.policy + Data([10])
        #expect(throws: DeliveryError.self) {
            try Delivery.evaluate(projection: input, passport: sample.passport, policy: changedPolicy)
        }
        #expect(throws: DeliveryError.self) {
            try Delivery.evaluate(projection: input, passport: sample.passport + Data([10]), policy: sample.policy)
        }
        let json = String(decoding: input, as: UTF8.self)
        for pair in [("schemaVersion", "secret"), ("\"schemaVersion\":", "\"schemaVersion\":1,\"schemaVersion\":"),
                     ("isolated", "production"), ("sha256:", "modified:")] {
            let data = Data(json.replacingOccurrences(of: pair.0, with: pair.1).utf8)
            #expect(data != input)
            #expect(throws: (any Error).self) {
                try Delivery.evaluate(projection: data, passport: sample.passport, policy: sample.policy)
            }
        }
    }
}
