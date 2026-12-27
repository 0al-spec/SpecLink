import CatalogModel
import Foundation
import SpecEvidence

enum UseReportCommand: String {
    case route = "--report-use", prompt = "--report-prompt", delivery = "--report-delivery"

    func run(_ arguments: [String], encoder: JSONEncoder) throws {
        func read(_ index: Int) throws -> Data {
            try Data(contentsOf: URL(fileURLWithPath: arguments[index]))
        }
        func retained(_ index: Int) throws -> EvidenceFile {
            try EvidenceFile(contentsOf: URL(fileURLWithPath: arguments[index]))
        }
        let report: UseReport
        switch self {
        case .delivery:
            guard arguments.count == 6 else {
                throw Catalog.Problem("Expected passport, receiver plan, pinned digest and journal")
            }
            let delivery = try ReceiverPlan.review(passport: read(2), plan: read(3), digest: arguments[4],
                                                   journal: { try read(5) })
            var output = try delivery.json()
            output.append(0x0A)
            FileHandle.standardOutput.write(output)
            if delivery.status == .missingEvidence { exit(2) }
            if delivery.status != .consistent { exit(1) }
            return
        case .route:
            guard arguments.count >= 7 else {
                throw Catalog.Problem("Expected workspace, passport, mapping, request and plan")
            }
            report = try UseVerifier.route(workspace: URL(fileURLWithPath: arguments[2], isDirectory: true),
                passport: read(3), mapping: read(4), request: read(5), usePlan: read(6),
                observations: { try arguments.indices.dropFirst(7).map(read) })
        case .prompt:
            guard arguments.count >= 9 else {
                throw Catalog.Problem("Expected passport, plan, environment, task, request, terminal and stdout")
            }
            report = try UseVerifier.supervisor(task: CheckedJSON.decode(SupervisorTask.self, from: read(5)),
                passport: read(2), usePlan: read(3), environment: read(4), request: read(6),
                observations: { try arguments.indices.dropFirst(9).map(read) },
                terminal: { try retained(7) }, stdout: { try retained(8) })
        }
        print(String(decoding: try encoder.encode(report), as: UTF8.self))
        let code = report.respond(using: ExitCode())
        if code != 0 { exit(code) }
    }
}

private struct ExitCode: UseResponse {
    func consistent(_ report: UseReport) -> Int32 { 0 }
    func inconsistent(_ report: UseReport) -> Int32 { 1 }
    func missingEvidence(_ report: UseReport) -> Int32 { 2 }
    func stale(_ report: UseReport) -> Int32 { 3 }
    func unsupported(_ report: UseReport) -> Int32 { 4 }
}
