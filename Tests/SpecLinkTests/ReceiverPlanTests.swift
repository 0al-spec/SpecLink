import CatalogModel
import Foundation
@testable import SpecEvidence
import Testing

enum ReceiverFixture {
    static func plan(_ jobs: [DeliveryJob], run: UUID, operation: UUID,
                     codes: Set<UInt32> = [1, 2]) throws -> DeliveryPlan {
        let passport = try passport()
        let plan = try request(passport, jobs: jobs, run: run, operation: operation, codes: codes)
        return try ReceiverPlan.resolve(passport: passport, plan: plan, digest: Catalog.sha256(plan))
    }

    static func request(_ bytes: Data, jobs: [DeliveryJob], run: UUID = UUID(), operation: UUID = UUID(),
                        codes: Set<UInt32> = [1, 2]) throws -> Data {
        try JSONEncoder().encode(ReceiverPlan(
            passportDigest: Catalog.sha256(bytes), revision: "fixture", artifactDigest: Catalog.sha256(Data("panel".utf8)),
            profile: "panel_write_v1", scope: "observed_use", mapping: "local", binding: "panel-write",
            criterion: "apply", run: run, operation: operation, jobs: jobs, codes: codes.sorted()))
    }

    /// A synthetic draft with distinct obligations for offer and application.
    static func passport() throws -> Data {
        let fields = [
            ("decision", ["job", "choice", "code"]),
            ("send", ["argument", "dispatch", "address", "generation", "accepted", "code"]),
            ("read", ["dispatch", "address", "generation", "read", "code", "discard", "filter"]),
            ("entry", ["read", "receiver", "code"]),
            ("effect", ["write", "refusal"])
        ]
        let elements = fields.enumerated().map { index, field -> [String: Any] in
            let role = field.0
            var element: [String: Any] = [
                "id": role, "role": role, "anchors": [[
                    "repository": "Panel", "revision": "fixture", "language": "swift",
                    "module": "Panel", "path": "Sources/Panel.swift", "symbol": role
                ]]
            ]
            if index > 0 {
                element["uses"] = [["element_id": fields[index - 1].0, "relation": "consumes"]]
            }
            return element
        }
        let probes: [[String: Any]] = fields.map { role, attributes in
            ["id": "panel.\(role)", "event": "fp.feature.code_path.executed", "level": "L6",
             "required": true, "element_ids": [role], "required_runtime_fields": ["operation_id", "invocation_id"],
             "attributes": attributes]
        }
        let document: [String: Any] = [
            "artifact_kind": "feature_passport", "schema_version": 1,
            "metadata": ["passport_id": "fp.demo.panel", "feature_id": "feature.demo.panel",
                         "version": "0.1.0", "status": "draft", "issuer": "fixture"],
            "spec": [
                "intent": ["summary": "Route decisions to assigned panels.", "acceptance_criteria": [
                    ["id": "offer", "text": "The queue accepts the job."],
                    ["id": "apply", "text": "The assigned panel applies the decision subject to its age policy."]
                ]],
                "implementation": [
                    "repositories": [["name": "Panel"]], "elements": elements,
                    "bindings": [
                        ["id": "queue", "acceptance_criteria_ids": ["offer"], "element_ids": ["decision", "send"]],
                        ["id": "panel-write", "acceptance_criteria_ids": ["apply"], "element_ids": fields.map(\.0)]
                    ]
                ],
                "evidence": ["required_level": "L6", "probes": probes],
                "privacy": ["pii_allowed": false, "retention_days": 1, "raw_payload_storage": false]
            ] as [String: Any]
        ]
        return try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
    }
}

private let panelJob = DeliveryJob(id: UUID(), dispatch: UUID(), receiver: UUID(), generation: 1, policy: .oneWrite)

private func rejectTarget(_ passport: Data, plan: Data, digest: String) {
    #expect(throws: Catalog.Problem.self) {
        try ReceiverPlan.review(passport: passport, plan: plan, digest: digest) {
            Issue.record("Read observations before resolving the receiver target")
            return []
        }
    }
}

@Test
func receiverTargetPinsOriginalBytesBeforeReplay() throws {
    let passport = try ReceiverFixture.passport()
    let plan = try ReceiverFixture.request(passport, jobs: [panelJob])
    let digest = Catalog.sha256(plan)
    let resolved = try ReceiverPlan.resolve(passport: passport, plan: plan, digest: digest)
    #expect(resolved.source.passportDigest == Catalog.sha256(passport))
    #expect(resolved.source.planDigest == digest)
    #expect(resolved.source.effect == "panel.effect")
    rejectTarget(passport + Data([32]), plan: plan, digest: digest)
    rejectTarget(passport, plan: plan + Data([32]), digest: digest)
    let extra = Data(#"{"mappingDigest":"required","#.utf8) + plan.dropFirst()
    rejectTarget(passport, plan: extra, digest: Catalog.sha256(extra))
    let duplicate = Data(#"{"scope":"output_agreement","#.utf8) + plan.dropFirst()
    rejectTarget(passport, plan: duplicate, digest: Catalog.sha256(duplicate))
    for (key, value) in [("criterion", "offer"), ("binding", "queue"), ("scope", "output_agreement"),
                         ("mapping", "specgraph"), ("revision", "elsewhere"), ("artifactDigest", "stale")] {
        let changed = try changing(plan, key, to: value)
        rejectTarget(passport, plan: changed, digest: Catalog.sha256(changed))
    }
}

@Test
func receiverTargetRejectsRepinnedAmbiguityAndExternalMapping() throws {
    let passport = try ReceiverFixture.passport()
    let text = String(decoding: passport, as: UTF8.self)
    let ambiguous = try changing(passport, "spec.implementation.bindings", to: [
        ["id": "panel-write", "acceptance_criteria_ids": ["apply"],
         "element_ids": ["decision", "send", "read", "entry", "effect"]],
        ["id": "another", "acceptance_criteria_ids": ["apply"], "element_ids": ["effect"]]
    ])
    let external = try changing(passport, "spec.implementation.bindings", to: [
        ["id": "panel-write", "acceptance_criteria_ids": ["apply"],
         "element_ids": ["decision", "send", "read", "entry", "effect"], "contract_ref_ids": ["upstream"]]
    ])
    let mapped = String(decoding: external, as: UTF8.self).replacingOccurrences(
        of: #""spec":{"#, with: #""spec":{"contract_refs":[{"id":"upstream","provider":"specgraph","relation":"implements","locator":{"node_id":"PANEL-SPEC-0001"}}],"#)
    let extraProbe = text.replacingOccurrences(of: #""probes":["#, with: """
        "probes":[{"id":"second","element_ids":["effect"],"event":"fp.feature.code_path.executed",
        "level":"L6","required":true},
        """)
    for changed in [ambiguous, Data(mapped.utf8),
                    Data(extraProbe.utf8),
                    Data(text.replacingOccurrences(of: "panel.effect", with: "panel.send").utf8),
                    Data(text.replacingOccurrences(of: "panel.effect", with: "panel.receipt").utf8),
                    Data(text.replacingOccurrences(of: #""required":true"#, with: #""required":false"#).utf8),
                    Data(text.replacingOccurrences(of: #""write""#, with: #""ack""#).utf8),
                    Data(text.replacingOccurrences(of: #""consumes""#, with: #""invokes""#).utf8)] {
        let plan = try ReceiverFixture.request(changed, jobs: [panelJob])
        rejectTarget(changed, plan: plan, digest: Catalog.sha256(plan))
    }
}

@Test
func receiverTargetRejectsUnassignedOrRepeatedDispatches() throws {
    let passport = try ReceiverFixture.passport()
    let other = DeliveryJob(id: UUID(), dispatch: panelJob.dispatch, receiver: UUID(), generation: 1, policy: .oneWrite)
    for jobs in [[], [panelJob, panelJob], [panelJob, other]] {
        let plan = try ReceiverFixture.request(passport, jobs: jobs)
        rejectTarget(passport, plan: plan, digest: Catalog.sha256(plan))
    }
}
