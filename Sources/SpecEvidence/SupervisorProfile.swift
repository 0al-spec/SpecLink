import CatalogModel
import Foundation

extension UseVerifier {
    /// Replays a retained full dry run. No process or agent is started.
    /// The host supplies the intended task independently of the output.
    /// Readers run at most once after the request, plan and journal checks.
    /// The terminal is decoded before stdout is requested. Supply `.missing`
    /// for an absent file and `.retained(Data())` for a retained empty file.
    /// - Throws: Invalid inputs, malformed records and reader errors.
    public static func supervisor(task: SupervisorTask, passport: Data, usePlan: Data,
                                  environment: Data, request: Data, observations: () throws -> [Data],
                                  terminal: () throws -> EvidenceFile,
                                  stdout: () throws -> EvidenceFile) throws -> UseReport {
        try task.validate()
        let run = try CheckedJSON.decode(PromptRun.self, from: request)
        let revision = try run.validate(environment, task: task)
        let resolved = try LocalUsePlan(passport: passport, plan: usePlan, digest: run.use_plan_digest,
                                        binding: "prompt-binding", criterion: "prompt-agrees", revision: revision,
                                        roles: PromptRun.roles, links: PromptRun.links)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let context = UseContext(plan: resolved.plan, planDigest: run.use_plan_digest,
                                 requestDigest: Catalog.sha256(request), passport: resolved.passport,
                                 operationID: run.operation_id, artifactDigest: run.artifact_digest,
                                 revision: revision, delivery: .init(environment: "local", platform: "supervisor-dry-run"),
                                 contract: nil, sources: resolved.sources,
                                 expectationDigest: Catalog.sha256(try encoder.encode(task)))
        return try replay(context: context, profile: "supervisor_prompt_v1", passport: passport,
                          plan: resolved.plan, links: PromptRun.links, observations: observations) { journal in
            let end = try terminal().contents
            let release = try end.terminal(initialState: run.state_sha256)
            let file = try stdout().contents
            let artifacts = end.artifacts(named: "terminal.json") + file.artifacts(named: "stdout")
            return run.assess(journal, context: context, release: release, stdout: file.output,
                              task: task, artifacts: artifacts)
        }
    }
}

private struct PromptRun: Decodable {
    static let links = DecisionUsePlan.Links(input: "decision_event_id", output: "render_event_id")
    static let roles: [LocalUsePlan.Role] = [
        .init(element: "select", fields: ["state_sha256", "snapshot_sha256", "binary_sha256",
                                          "policy_sha256", "selected_id"]),
        .init(element: "render", fields: ["state_sha256", "bound_id"]),
        .init(element: "publish", fields: ["state_sha256", "final_state_sha256", "exit_code",
                                           "disposition", "stdout_bytes", "stdout_sha256"])
    ]
    let operation_id, use_plan_digest, artifact_digest, expected_id: String
    let state_sha256, snapshot_sha256, policy_sha256, binary_sha256: String

    func validate(_ environment: Data, task: SupervisorTask) throws -> String {
        struct Environment: Decodable { let specgraph_commit, binary_sha256: String }
        let build = try CheckedJSON.decode(Environment.self, from: environment)
        guard artifact_digest == Catalog.sha256(environment), binary_sha256 == build.binary_sha256,
              !build.specgraph_commit.isEmpty, expected_id == task.id,
              !operation_id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              [state_sha256, snapshot_sha256, policy_sha256, binary_sha256].allSatisfy({
                  Catalog.isSHA256("sha256:" + $0)
              }) else {
            throw Catalog.Problem("Mismatched Supervisor run inputs")
        }
        return build.specgraph_commit
    }

    func assess(_ journal: UseJournal, context: UseContext, release: any PromptRelease,
                stdout: any PromptOutput, task: SupervisorTask, artifacts: [UseArtifact]) -> UseReport {
        var issues: [UseFinding] = []
        var matches: [UseMatch] = []
        if let decision = journal.decision {
            var check = UseComparison(decision, .decision)
            check.check("state_sha256", state_sha256)
            check.check("snapshot_sha256", snapshot_sha256)
            check.check("binary_sha256", binary_sha256)
            check.check("policy_sha256", policy_sha256)
            check.check("selected_id", task.id, showing: [task.id])
            issues += check.findings
            matches += check.matches
        }
        if let input = journal.input {
            var check = UseComparison(input, .consumerInput)
            check.check("state_sha256", state_sha256)
            check.check("bound_id", task.id, showing: [task.id])
            issues += check.findings
            matches += check.matches
        }
        if let publication = journal.output {
            var check = UseComparison(publication, .output)
            check.check("state_sha256", state_sha256)
            issues += release.assess(check, stdout: stdout, for: task)
        } else {
            issues += release.withoutPublication(stdout)
        }
        if !journal.findings.isEmpty || issues.contains(where: { $0.reason != .staleRefusal }) {
            issues.removeAll { $0.reason == .staleRefusal }
        }
        return journal.report(context, adding: issues, matches: matches, artifacts: artifacts)
    }
}
