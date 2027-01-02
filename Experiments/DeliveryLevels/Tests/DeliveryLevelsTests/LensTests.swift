import Foundation
import Testing
@testable import DeliveryLevels

struct LensTests {
    private struct Fixture {
        let history, passport, policy, checks: Data
        let rows: [Projection.Activation]

        init(missing: Observation.Kind? = nil, extraTime: Int64 = 0) throws {
            let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            passport = try Data(contentsOf: package.deletingLastPathComponent().appendingPathComponent("PlayerResume/passport.json"))
            policy = try Data(contentsOf: package.appendingPathComponent("policy.json"))
            let source = String(repeating: "d", count: 40)
            let rollout = UUID().uuidString
            let builds = ["A", "B"].map { name in
                Projection.Build(source: source, build: Delivery.digest(Data(name.utf8)), configuration: name,
                                 flags: name == "A" ? ["-c", "release"] : ["-c", "release", "-Xswiftc", "-DREGRESS_START"])
            }
            rows = [0, 0, 1, 1, 0].enumerated().map { index, binary -> Projection.Activation in
                let build = builds[binary]
                let scope = Scope(environment: "isolated", channel: "pilot", activation: UUID().uuidString,
                                  feature: "feature.player.resume", version: "0.1.1", source: source,
                                  build: build.build, configuration: build.configuration, audience: "local",
                                  flag: "resume", rollout: rollout, enabled: index != 2)
                let start = 1_700_000_000_000 + Int64(index) * 100 + (index == 4 ? extraTime : 0)
                let attempt = Attempt(scope: scope, media: "clip-a", apiMS: 42_000, mode: "normal")
                let op = UUID().uuidString
                var events = [Observation]()
                if index != 0 {
                    for kind in [Observation.Kind.launch, .flag, .exposure, .execution, .command, .enginePlaying, .first, .later] {
                        if index == 3 && kind == missing { continue }
                        if index == 2 && ![.launch, .flag].contains(kind) { continue }
                        let frame = kind == .first || kind == .later
                        let media = frame || kind == .execution || kind == .command
                        let ms = kind == .first && index == 3 ? 0 : 42_000
                        let marker = String(42 << 10 | (ms / 100), radix: 2)
                        events.append(.init(scope: scope, operation: op, at: start + 8, kind: kind,
                                            media: media ? "clip-a" : nil, positionMS: media ? ms : nil,
                                            marker: frame ? marker : nil, presentedTime: frame ? (kind == .first ? 1 : 2) : nil))
                    }
                }
                let run = Run(scope: scope, session: UUID().uuidString, operation: op, observations: events)
                let end = index == 4 ? nil : start + 100 + (index == 3 ? extraTime : 0)
                return .init(scope: scope, start: start, end: end,
                             release: .init(scope: scope, at: start, transformation: "none", installed: scope.build),
                             attempt: attempt, run: index == 0 ? nil : run)
            }
            let projection = Projection(schemaVersion: 1, passportDigest: Delivery.digest(passport),
                                        policyDigest: Delivery.digest(policy), builds: builds, activations: rows)
            history = try JSONEncoder().encode(projection)
            func trial(_ ms: Int) -> ArgumentChecks.Capture.Trial {
                .init(session: UUID().uuidString, operation: UUID().uuidString, media: "clip-a", source: "api",
                      apiMS: 42_000, calls: 1, inputMS: ms)
            }
            let checks = ArgumentChecks(schemaVersion: 1, projectionDigest: Delivery.digest(history),
                                        passportDigest: projection.passportDigest, criterion: Delivery.position,
                                        test: "PlayerResume.verifyResumeArgument", captures: builds.map { build in
                .init(source: source, configuration: build.configuration, build: build.build, status: "passed",
                      flags: build.flags, normal: trial(42_000), control: trial(0))
            })
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            self.checks = try encoder.encode(checks) + Data([10])
        }

        func read(_ data: Data? = nil) throws -> PlayerLenses {
            try PlayerLenses.read(projection: history, passport: passport, policy: policy, arguments: data ?? checks)
        }
    }

    @Test func preserveIndependentBoundaries() throws {
        let fixture = try Fixture(missing: .command)
        let report = try fixture.read()
        let rows = report.activations
        #expect(rows.count == 5 && rows.first?.startMS == 0 && rows.last?.endMS == nil)
        #expect(rows[0].attempt == nil && rows[0].operation == nil)
        #expect(rows[2].attempt == "attempt-3" && rows[2].operation == nil)
        #expect(rows[3].operation == "op-4" && rows[3].inputMS == nil && rows[3].verification.inputMS == 42_000)
        #expect(rows[3].firstGap == "L6" && rows[3].firstMS == 0 && rows[3].laterMS == 42_000)
        #expect(rows[3].levels[6] == .unknown && rows[3].outcome == .violated && rows[3].levels[8] == .violated)
        #expect(rows[4].operation == "op-5" && rows[4].build == rows[1].build)
        #expect(report.testDigest == Delivery.digest(fixture.checks))
        let encoded = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
        for row in fixture.rows {
            for raw in [row.scope.activation, row.scope.rollout, row.run?.session, row.run?.operation].compactMap({ $0 }) {
                #expect(!encoded.contains(raw))
            }
        }
        for raw in ["clip-a", "marker", "presentedTime", "1700000000000", "observations"] { #expect(!encoded.contains(raw)) }
    }

    @Test func verificationNeedsFreshNormalAndControlInputs() throws {
        let fixture = try Fixture()
        let observations = try #require(fixture.rows[3].run)
        let text = String(decoding: fixture.checks, as: UTF8.self)
        let positive = try Delivery.read(ArgumentChecks.self, from: fixture.checks).captures[0].normal
        for (from, to) in [
            ("\"calls\":1", "\"calls\":2"), ("\"inputMS\":0", "\"inputMS\":42000"),
            ("\"inputMS\":42000", "\"inputMS\":0"), ("\"status\":\"passed\"", "\"status\":\"private\""),
            (positive.session, observations.operation), (positive.session, positive.operation.lowercased()),
            ("\"schemaVersion\":1", "\"schemaVersion\":1,\"secret\":\"raw\""),
            ("\"schemaVersion\":1", "\"schemaVersion\":1,\"schemaVersion\":1")
        ] {
            let data = Data(text.replacingOccurrences(of: from, with: to).utf8)
            try #require(data != fixture.checks)
            #expect(throws: (any Error).self) { try fixture.read(data) }
        }
        let stale = try Fixture()
        #expect(throws: DeliveryError.self) { try fixture.read(stale.checks) }
        let unsafe = try Fixture(extraTime: 9_007_199_254_740_992)
        #expect(throws: DeliveryError.self) { try unsafe.read() }
    }

    @Test func measuredZeroDoesNotTravelWithTheSourceRevision() throws {
        let fixture = try Fixture()
        let a = fixture.rows[1].scope, b = fixture.rows[3].scope
        func sample(_ source: String, _ artifact: String, _ configuration: String, complete: Bool = true) -> PlayerLenses.Quality.Sample {
            .init(source: source, build: artifact, configuration: configuration, complete: complete, value: 0)
        }
        let zero = sample(a.source, a.build, a.configuration)
        let value = PlayerLenses.Quality(scope: a, sample: zero)
        #expect(value.state == "measured" && value.value == 0)
        for other in [sample(b.source, b.build, a.configuration), sample(a.source, a.build, "B"),
                      sample("foreign", a.build, "A"), sample(a.source, a.build, "A", complete: false)] {
            let quality = PlayerLenses.Quality(scope: a, sample: other)
            #expect(quality.state == "uncollected" && quality.incompatible == true && quality.value == nil)
        }
        let excluded = PlayerLenses.Quality(scope: b, sample: zero)
        #expect(excluded.incompatible == true && excluded.value == nil)
        let live = try fixture.read()
        #expect(live.activations.allSatisfy { $0.quality.value == nil && $0.quality.state == "uncollected" })
        #expect(live.activations[3].outcome == .violated)
    }
}
