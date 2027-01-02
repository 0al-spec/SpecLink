import Admission
import Foundation
import SwiftProofBindings
import Testing

// The table supplies literal expectations. This local adapter chooses how
// to exercise each input through Admission without passing verdicts to Player.
@MainActor
struct ReviewedResumeTests {
    @Test func reviewedInventory() throws {
        let review = try Review.load()
        let supported = [
            ResumePosition.scenarios.regression, ResumePosition.scenarios.known,
            ResumePosition.scenarios.loss, ResumePosition.scenarios.boundary
        ]
        let selected = supported.flatMap { review.examples(for: $0) }
        #expect(selected.count == review.table.examples.count)
        #expect(Set(selected.map(\.id)) == Set(ExampleID.allCases))
        #expect(review.table.unbound.map(\.status).sorted() == ["missing_binding", "missing_expectation", "unsupported_step"])
        // .reversed changes slot order, not the two media positions.
        #expect(selected.filter { $0.adapter.unsupported }.map(\.id) == [.reversed])
    }

    @Test(.verifies(ResumePosition.scenarios.regression))
    func reviewedRegression() throws {
        try replay([.reference, .restart, .wrongVideo], excluding: [.reversed])
    }

    @Test(.verifies(ResumePosition.scenarios.known))
    func reviewedKnown() throws {
        try replay([.knownTen, .knownZero])
    }

    @Test(.verifies(ResumePosition.scenarios.loss))
    func reviewedLoss() throws {
        try replay([.loss])
    }

    // The four numeric controls reach the comparator through synthetic local
    // offsets. No displayed frame, app session or deployment is inferred.
    @Test(.verifies(ResumePosition.scenarios.boundary))
    func reviewedBoundary() throws {
        try replay([.lower, .upper, .below, .above])
    }

    private func replay(_ required: [ExampleID], excluding gaps: [ExampleID] = []) throws {
        let traits = Test.current?.traits.compactMap { ($0 as? VerifiesScenario)?.scenario }
        let scenario = try #require(traits?.first)
        try #require(traits == [scenario])
        try #require(ResumePosition.scenarios.all.contains(scenario))
        let review = try Review.load()
        let rows = review.examples(for: scenario)
        try #require(rows.filter { !$0.adapter.unsupported }.map(\.id) == required)
        try #require(rows.filter { $0.adapter.unsupported }.map(\.id) == gaps)
        let address = try review.node.scenario(id: scenario.id)
        let criterion = try review.node.criterion(at: scenario.acceptance)
        try #require(criterion.pointer == scenario.acceptance)
        try #require(address.title == scenario.title && address.steps.map(\.text) == scenario.steps)
        try #require(criterion.nodeID == scenario.nodeID && criterion.revision == scenario.nodeDigest)
        try #require(review.table.criterion == scenario.criterion && scenario.criteria == [scenario.criterion])
        for row in rows where required.contains(row.id) {
            let step = try #require(address.steps.first { $0.index == row.step })
            try #require(step.pointer == "\(address.pointer)/steps/\(row.step)")
            try #require(step.text == scenario.steps[row.step])
            let label = Comment(rawValue: "\(row.id.rawValue) · \(address.id)#\(step.pointer)")
            try row.check(scenario: scenario, label: label)
        }
    }
}

private struct Review {
    struct Table: Decodable {
        struct Gap: Decodable { let status: String }
        let node, revision, configurationSHA256, criterion: String
        let examples: [Example]
        let unbound: [Gap]
    }
    struct Configuration: Decodable {
        struct Outcome: Decodable { let map, mapDigest, criterionPointer: String }
        let outcome: Outcome
    }

    struct Map: Decodable {
        struct Link: Decodable {
            let id, acceptance: String
            let criteria: [String]
        }
        let scenarios: [Link]
    }

    let table: Table
    let node: SwiftProofNode

    static func load() throws -> Self {
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let root = package.deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Experiments/GeneratedPlayerTests/review.json"))
        // Same reviewed bytes as M13's pinned(raw). No fallback or re-pinning at test time.
        try #require(SwiftProofNode.digest(of: data) ==
                     "sha256:5c21647e21ba9967ecee89db3723e384e43a9e993aeb4b7152768f5e5684aa12")
        let table = try JSONDecoder().decode(Table.self, from: data)
        let config = try Data(contentsOf: package.appendingPathComponent("SpecScenarios.json"))
        try #require(SwiftProofNode.digest(of: config) == "sha256:" + table.configurationSHA256)
        let policy = try JSONDecoder().decode(Configuration.self, from: config).outcome
        let mapBytes = try Data(contentsOf: root.appendingPathComponent(policy.map))
        try #require(SwiftProofNode.digest(of: mapBytes) == policy.mapDigest)
        let links = try JSONDecoder().decode(Map.self, from: mapBytes).scenarios
        let generated = ResumePosition.scenarios.all
        try #require(links.map(\.id) == generated.map(\.id))
        for (link, scenario) in zip(links, generated) {
            // LOSS selects /acceptance/3 even though the product criterion points to /acceptance/0.
            try #require(scenario.acceptance == link.acceptance && scenario.criteria == link.criteria)
            try #require(scenario.mapDigest == policy.mapDigest && scenario.criterionPointer == policy.criterionPointer)
        }
        let spec = ResumePosition.scenarios.regression
        try #require(table.node == spec.nodeID && table.revision == spec.nodeDigest)
        let bytes = try Data(contentsOf: root.appendingPathComponent(spec.nodePath))
        let node = try SwiftProofNode.load(bytes, id: table.node, digest: table.revision)
        return Self(table: table, node: node)
    }

    func examples(for scenario: SpecScenario) -> [Example] {
        table.examples.filter { "SPECLINK-RESUME-0052-" + $0.scenario == scenario.id }
    }
}

private enum ExampleID: String, Decodable, CaseIterable {
    case reference, restart, reversed, wrongVideo, knownZero, knownTen, loss
    case lower, upper, below, above
}

private struct Example: Decodable {
    let id: ExampleID
    let scenario: String
    let step: Int
    let number, saved, remembered: Int?
    let slots: [Slot]?
    let expect: Oracle

    enum Adapter {
        case playback(PlaybackMode), comparator(PlaybackMode), unsupportedOrder
        var unsupported: Bool {
            if case .unsupportedOrder = self { return true }
            return false
        }
    }

    var adapter: Adapter {
        switch id {
        case .reference, .knownZero, .knownTen: .playback(.normal)
        case .restart: .playback(.regression)
        case .wrongVideo: .playback(.wrongVideo)
        case .loss: .playback(.missing)
        case .lower: .comparator(.minusBoundary)
        case .upper: .comparator(.boundary)
        case .below: .comparator(.minusBeyond)
        case .above: .comparator(.beyond)
        case .reversed: .unsupportedOrder
        }
    }

    enum Slot: Decodable {
        case missing, position(Int), other
        init(from decoder: Decoder) throws {
            let input = try decoder.singleValueContainer()
            if input.decodeNil() { self = .missing }
            else if let ms = try? input.decode(Int.self) { self = .position(ms) }
            else {
                let marker = try input.decode(String.self)
                try #require(marker == "other")
                self = .other
            }
        }
    }

    struct Oracle: Decodable {
        let position: Int
        let argument: Int?
        let verdict: String
        init(from decoder: Decoder) throws {
            var input = try decoder.unkeyedContainer()
            position = try input.decode(Int.self)
            argument = try input.decodeIfPresent(Int.self)
            verdict = try input.decode(String.self)
            try #require(input.isAtEnd)
        }
    }

    @MainActor
    func check(scenario: SpecScenario, label: Comment) throws {
        let history: PlaybackHistory = remembered.map { .current(media: "clip-a", positionMS: $0) } ?? .unknown
        let source: PlaybackSource = remembered == nil ? .api : .player
        let player: Player
        let argument: Int
        let ordered: [Slot]
        switch adapter {
        case .playback(let mode):
            player = try Player(apiMS: #require(saved), history: history, mode: mode)
            argument = try #require(expect.argument)
            ordered = try #require(slots)
        case .comparator(let mode):
            // Independent 42-second fixture from BOUNDARY/Given. M13 supplies
            // a numeric sample and no play argument for these four controls.
            try #require(expect.argument == nil)
            player = Player(apiMS: 42_000, mode: mode)
            argument = 42_000
            ordered = [.position(try #require(number))]
        case .unsupportedOrder:
            Issue.record("Admission cannot script two arbitrary positions")
            return
        }
        let report = try player.resume()

        #expect(report.criterion == scenario.criterion, label)
        #expect(report.digest == scenario.passportDigest, label)
        #expect(report.expectedMS == expect.position, label)
        #expect(report.expectedSource == source && report.source == source, label)
        #expect(report.decision == .at(expect.position), label)
        #expect(report.input == .at(argument), label)
        #expect(report.entries == 1 && report.commands == 1, label)
        #expect(report.receipt == .sent(true), label)
        #expect(report.verdict.status == expect.verdict, label)
        #expect(report.media == "clip-a", label)
        var readings = report.readings.makeIterator()
        for (index, slot) in ordered.enumerated() {
            if case .missing = slot {
                try #require(index == 0)
                #expect(report.first == .unobserved, label)
                continue
            }
            let item = readings.next()
            let reading = try #require(item, label)
            #expect(reading.scope == report.attempt, label)
            #expect(reading.slot == (index == 0 ? .first : .later), label)
            switch slot {
            case .position(let ms):
                #expect(reading.media == "clip-a" && reading.positionMS == ms, label)
            case .other:
                #expect(reading.media == "clip-b" && reading.positionMS == expect.position, label)
            case .missing: break
            }
        }
        let extra = readings.next()
        #expect(extra == nil, label)
    }
}
