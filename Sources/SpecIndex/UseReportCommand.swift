import CatalogModel
import Foundation
import SpecEvidence

enum UseReportCommand: String {
    case route = "--report-use", prompt = "--report-prompt"

    func run(_ arguments: [String], encoder: JSONEncoder) throws {
        func read(_ index: Int) throws -> Data {
            try Data(contentsOf: URL(fileURLWithPath: arguments[index]))
        }
        func retained(_ index: Int) throws -> Data? {
            do { return try read(index) } catch CocoaError.fileReadNoSuchFile { return nil }
        }
        let report: UseReport
        switch self {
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
        switch report.status {
        case .consistent: return
        case .inconsistent: exit(1)
        case .missingEvidence: exit(2)
        case .stale: exit(3)
        case .unsupported: exit(4)
        }
    }
}
