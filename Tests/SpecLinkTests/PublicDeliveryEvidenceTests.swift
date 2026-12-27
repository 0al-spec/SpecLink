import CatalogModel
import Foundation
import SpecEvidence
import SpecLink
import Testing

/// A host using only public APIs. Its passport has its own binding, criterion,
/// element IDs and probe IDs. Its digest is pinned independently of the journal.
private struct ReceiverClient {
    let run = UUID(), operation = UUID(), job = UUID(), dispatch = UUID(), receiver = UUID()
    let revision = String(repeating: "a", count: 40)
    typealias Object = [String: Any]

    func target() throws -> Data {
        var document = try #require(JSONSerialization.jsonObject(with: ReceiverFixture.passport()) as? Object)
        var spec = try #require(document["spec"] as? Object)
        var implementation = try #require(spec["implementation"] as? Object)
        var evidence = try #require(spec["evidence"] as? Object)
        var elements = try #require(implementation["elements"] as? [Object])
        var probes = try #require(evidence["probes"] as? [Object])
        for i in elements.indices {
            let role = try #require(elements[i]["role"] as? String)
            elements[i]["id"] = "stage-\(role)"
            elements[i]["anchors"] = [["repository": "Lane", "revision": revision, "language": "swift",
                                        "module": "Lane", "path": "Sources/Lane.swift", "symbol": role]]
            if i > 0 {
                elements[i]["uses"] = [["element_id": try #require(elements[i - 1]["id"] as? String),
                                         "relation": "consumes"]]
            }
            probes[i]["id"] = "lane.\(role)"
            probes[i]["element_ids"] = ["stage-\(role)"]
        }
        implementation["elements"] = elements
        implementation["repositories"] = [["name": "Lane"]]
        implementation["bindings"] = [
            ["id": "lane-queue", "acceptance_criteria_ids": ["offer"], "element_ids": ["stage-decision", "stage-send"]],
            ["id": "lane-write", "acceptance_criteria_ids": ["change"], "element_ids": elements.map { $0["id"]! }]
        ]
        evidence["probes"] = probes
        spec["implementation"] = implementation
        spec["evidence"] = evidence
        var intent = try #require(spec["intent"] as? Object)
        var criteria = try #require(intent["acceptance_criteria"] as? [Object])
        criteria[1]["id"] = "change"
        intent["acceptance_criteria"] = criteria
        spec["intent"] = intent
        document["spec"] = spec
        return try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
    }

    func plan(_ passport: Data, edit: (inout Object) -> Void = { _ in }) throws -> Data {
        let roles = ["decision", "send", "read", "entry", "effect"]
        let selected = Dictionary(uniqueKeysWithValues: roles.map {
            ($0, ["element": "stage-\($0)", "probe": "lane.\($0)"])
        })
        let assignment: Object = ["id": job.uuidString, "dispatch": dispatch.uuidString,
                                  "receiver": receiver.uuidString, "generation": 1,
                                  "policy": ["oneWrite": [:]]]
        var plan: Object = [
            "profile": "receiver_write_v1", "scope": "observed_use", "mapping": "local",
            "binding": "lane-write", "criterion": "change", "roles": selected,
            "run": run.uuidString.lowercased(), "operation": operation.uuidString,
            "passportDigest": Catalog.sha256(passport), "revision": revision,
            "artifactDigest": Catalog.sha256(Data("lane".utf8)), "jobs": [assignment], "codes": [1, 2]
        ]
        edit(&plan)
        return try JSONSerialization.data(withJSONObject: plan, options: [.sortedKeys])
    }

    private final class Recorder: @unchecked Sendable {
        let lock = NSLock()
        var records: [DeliveryEvent] = []

        func offer(_ event: DeliveryEvent) -> Bool {
            lock.withLock { records.append(event) }
            return true
        }
    }

    func record() -> DeliveryJournal {
        let buffer = Recorder()
        let recorder = DeliveryRecording(run: run, operation: operation, job: job,
                                         offer: { buffer.offer($0) }, dropped: { _ in })
        let token = recorder.message(dispatch: dispatch, address: receiver, generation: 1)
        recorder.send(decide: { UInt32(1) }, bind: { $0 }, decision: { $0 }, input: { $0 },
                      message: { _ in token }, consume: { _ in true })
        let read = recorder.read(token, code: 1)
        read.enter(receiver: receiver, code: 1).write()
        return DeliveryJournal(events: buffer.lock.withLock { buffer.records })
    }
}

@Test
func publicReceiverJournalReviewsARepinnedNativeChain() throws {
    let client = ReceiverClient()
    let passport = try client.target()
    let plan = try client.plan(passport)
    let digest = Catalog.sha256(plan)
    let recording = client.record()
    let bytes = try JSONEncoder().encode(recording)
    let typed = try ReceiverPlan.review(passport: passport, plan: plan, digest: digest, observations: { recording })
    let persisted = try ReceiverPlan.review(passport: passport, plan: plan, digest: digest, journal: { bytes })
    let resolved = try ReceiverPlan.resolve(passport: passport, plan: plan, digest: digest)
    let reversed = try resolved.review(journal: .init(events: Array(recording.events.reversed())))
    #expect(typed == persisted)
    #expect(try typed.json() == reversed.json())
    #expect(persisted.source.roles.effect.probe == "lane.effect")
    #expect(persisted.source.criterion == "change")
    #expect(persisted.source.artifactDigest == Catalog.sha256(Data("lane".utf8)))
    #expect(persisted.source.planDigest == digest)
    #expect(persisted.source.passportDigest == Catalog.sha256(passport))
    #expect(persisted.operation == client.operation)
    #expect(persisted.run == client.run)
    #expect(persisted.status == .consistent)
    #expect(persisted.jobs[0].applications == 1)
    #expect(persisted.jobs[0].trace.argument == .observed(1))
    #expect(persisted.jobs[0].endpoint == .observed(.written))
    let object = try #require(JSONSerialization.jsonObject(with: persisted.json()) as? [String: Any])
    #expect(object["status"] as? String == persisted.status.rawValue)
    #expect(object["mode"] as? String == "provider_reported")
    #expect(object["admission"] as? String == "not_evaluated")
}

@Test
func publicReceiverRejectsUnsupportedOrExtraPlanMembersBeforeReading() throws {
    let client = ReceiverClient()
    let bytes = try client.target()
    func reject(_ passport: Data, _ request: Data) {
        #expect(throws: (any Error).self) {
            try ReceiverPlan.review(passport: passport, plan: request, digest: Catalog.sha256(request), journal: {
                Issue.record("Opened a journal before resolving the exact target")
                return Data()
            })
        }
    }

    let request = try client.plan(bytes)
    let legacy = try ReceiverFixture.passport()
    let job = DeliveryJob(id: client.job, dispatch: client.dispatch, receiver: client.receiver,
                          generation: 1, policy: .oneWrite)
    let old = try ReceiverFixture.request(legacy, jobs: [job])
    for value in [[:], ["effect": [:]]] as [[String: Any]] {
        reject(legacy, Data(#"{"roles":"#.utf8) + (try JSONSerialization.data(withJSONObject: value)) +
                Data(",".utf8) + old.dropFirst())
    }
    for (path, value) in [("roles.decision.element", "stage-send"), ("roles.read.probe", "lane.entry"),
                          ("binding", "lane-queue"), ("criterion", "offer"), ("profile", "unknown"),
                          ("scope", "output_agreement"), ("mapping", "external"), ("revision", "ad-hoc"),
                          ("revision", String(repeating: "A", count: 40))] {
        reject(bytes, try changing(request, path, to: value))
    }
    for codes in [[], [1, 1], [-1], [4_294_967_296]] {
        reject(bytes, try changing(request, "codes", to: codes))
    }
    reject(bytes, try client.plan(bytes) { $0["roles"] = nil })
    reject(bytes, Data(#"{"scope":"observed_use","#.utf8) + request.dropFirst())
    reject(bytes, Data(#"{"external":{},"#.utf8) + request.dropFirst())
    reject(bytes, try changing(request, "roles.effect", to: ["element":"stage-effect", "probe":"lane.effect", "extra":"x"]))
    typealias Object = ReceiverClient.Object
    let document = try #require(JSONSerialization.jsonObject(with: bytes) as? Object)
    let spec = try #require(document["spec"] as? Object)
    let implementation = try #require(spec["implementation"] as? Object)
    let elements = try #require(implementation["elements"] as? [Object])
    let evidence = try #require(spec["evidence"] as? Object)
    let probes = try #require(evidence["probes"] as? [Object])
    func rejectMutation(_ path: String, _ values: [Object]) throws {
        let altered = try changing(bytes, path, to: values)
        reject(altered, try client.plan(altered))
    }

    for (key, value) in [("path", "../Lane.swift"), ("path", "Sources/Lane.md"),
                          ("language", "objc"), ("module", "  "), ("symbol", "\n")] {
        var broken = elements
        var anchors = try #require(elements[0]["anchors"] as? [Object])
        anchors[0][key] = value
        broken[0]["anchors"] = anchors
        try rejectMutation("spec.implementation.elements", broken)
    }
    var disconnected = elements
    disconnected[2]["uses"] = [["element_id": "stage-send", "relation": "calls"]]
    try rejectMutation("spec.implementation.elements", disconnected)
    for (key, value) in [("required", false as Any), ("id", "lane.entry" as Any),
                          ("attributes", ["accepted", "refusal"] as Any)] {
        var edited = probes
        edited[4][key] = value
        try rejectMutation("spec.evidence.probes", edited)
    }
}

@Test
func publicReceiverRequiresStrictJournalFieldsAndPreservesLostArgument() throws {
    let client = ReceiverClient()
    let passport = try client.target()
    let plan = try client.plan(passport)
    let digest = Catalog.sha256(plan)
    let journal = client.record()
    let bytes = try JSONEncoder().encode(journal)
    func review(_ bytes: Data) throws -> DeliveryReport {
        try ReceiverPlan.review(passport: passport, plan: plan, digest: digest, journal: { bytes })
    }
    let lost = journal.events.filter { event in
        if case .sample(_, let sample) = event, case .input = sample.point.link { return false }
        return true
    }
    let result = try review(JSONEncoder().encode(DeliveryJournal(events: lost)))
    #expect(result.status == .missingEvidence)
    #expect(result.jobs[0].trace.argument == .absent)
    #expect(result.jobs[0].applications == 0)
    #expect(result.jobs[0].lastLinked == .decision)
    #expect(throws: (any Error).self) { try review(Data(#"{"schema":1,"#.utf8) + bytes.dropFirst()) }
    #expect(throws: (any Error).self) { try review(Data(#"{"extra":0,"#.utf8) + bytes.dropFirst()) }
    var object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    var events = try #require(object["events"] as? [[String: Any]])
    var caller = try #require(events[0]["caller"] as? [String: Any])
    caller["raw"] = "secret"
    events[0]["caller"] = caller
    object["events"] = events
    let nested = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: (any Error).self) { try review(nested) }
}

/// A valid outer wrapper cannot repair a forged typed point imported separately.
@Test
func publicReceiverChecksEmbeddedPointReferencesOnBothPaths() throws {
    let client = ReceiverClient()
    let passport = try client.target()
    let plan = try client.plan(passport)
    let digest = Catalog.sha256(plan)
    let resolved = try ReceiverPlan.resolve(passport: passport, plan: plan, digest: digest)
    let journal = client.record()
    let output = try #require(journal.events.first { event in
        if case .sample(_, let sample) = event, case .output = sample.point.link { return true }
        return false
    })
    guard case .sample(_, let sample) = output, case .output(let result, let argument) = sample.point.link else {
        Issue.record("Expected the output event")
        return
    }
    let encoder = JSONEncoder()
    let event = String(decoding: try encoder.encode(output), as: UTF8.self)
    let complete = String(decoding: try encoder.encode(journal), as: UTF8.self)
    let forged = Data(event.replacingOccurrences(of: result.eventID.uuidString, with: argument.eventID.uuidString).utf8)
    let detached = try JSONDecoder().decode(DeliveryEvent.self, from: forged)
    let supplied = DeliveryJournal(events: journal.events.map { $0 == output ? detached : $0 })
    #expect(throws: (any Error).self) { try resolved.review(journal: supplied) }
    #expect(throws: (any Error).self) {
        try ReceiverPlan.review(passport: passport, plan: plan, digest: digest, observations: { supplied })
    }
    let collision = Data(complete.replacingOccurrences(of: result.eventID.uuidString, with: argument.eventID.uuidString).utf8)
    #expect(throws: (any Error).self) {
        try ReceiverPlan.review(passport: passport, plan: plan, digest: digest, journal: { collision })
    }

    guard case .write(let invocation) = journal.events.last else {
        Issue.record("Expected a write")
        return
    }
    let opposed = journal.events + [.refusal(invocation: invocation)]
    let observed = try resolved.review(journal: DeliveryJournal(events: opposed))
    #expect(observed.status == .inconsistent)
    #expect(observed.jobs[0].endpoint == .conflicting)
    #expect(observed.jobs[0].findings.contains { $0.boundary == .effect && $0.reason == .conflict })
    let reversed = try resolved.review(journal: DeliveryJournal(events: Array(opposed.reversed())))
    #expect(try reversed.json() == observed.json())
}

@Test
func publicReceiverRequiresAnUnconditionalProbeBeforeOpeningTheJournal() throws {
    let client = ReceiverClient()
    let passport = try client.target()
    typealias Object = ReceiverClient.Object
    let document = try #require(JSONSerialization.jsonObject(with: passport) as? Object)
    let spec = try #require(document["spec"] as? Object)
    let evidence = try #require(spec["evidence"] as? Object)
    let original = try #require(evidence["probes"] as? [Object])

    func pinned(_ probes: [Object]) throws -> DeliveryPlan {
        let bytes = try changing(passport, "spec.evidence.probes", to: probes)
        let request = try client.plan(bytes)
        return try ReceiverPlan.resolve(passport: bytes, plan: request, digest: Catalog.sha256(request))
    }
    let implicit = try pinned(original)
    let unconditional = original.map { probe in
        var updated = probe
        updated["required_when"] = "always"
        return updated
    }
    let explicit = try pinned(unconditional)
    #expect(explicit.source.roles == implicit.source.roles)
    #expect(explicit.source.passportDigest != implicit.source.passportDigest)

    let predicates = ["ui_or_user_entry_point", "durable_effect_expected", "user_visible_outcome_expected",
                      "headless_or_batch", "backend_only"]
    #expect(original.count == predicates.count)
    for (index, predicate) in predicates.enumerated() {
        var conditional = original
        conditional[index]["required_when"] = predicate
        let changed = try changing(passport, "spec.evidence.probes", to: conditional)
        let plan = try client.plan(changed)
        #expect(throws: (any Error).self) {
            try ReceiverPlan.review(passport: changed, plan: plan, digest: Catalog.sha256(plan), journal: {
                Issue.record("Opened the journal for a conditional probe")
                return Data()
            })
        }
    }
}
