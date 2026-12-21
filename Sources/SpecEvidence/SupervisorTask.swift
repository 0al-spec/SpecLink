import CatalogModel
import Foundation

/// The host retains this original expectation independently of the emitted
/// document. The dry-run profile permits one specific specification path.
public struct SupervisorTask: Codable, Sendable {
    public let id, title, goal: String

    public init(id: String, title: String, goal: String) {
        self.id = id
        self.title = title
        self.goal = goal
    }

    func validate() throws {
        guard id.range(of: #"^[A-Z][A-Z0-9_-]*-SPEC-[0-9]{4,}$"#, options: .regularExpression) != nil,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !title.contains(where: \.isNewline),
              !goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Catalog.Problem("Invalid Supervisor task expectation")
        }
    }

    func compare(_ bytes: Data) -> [UseFinding] {
        func mismatch(_ field: String) -> UseFinding { .init(.output, 3, .mismatch, field: field) }
        guard let text = String(data: bytes, encoding: .utf8) else { return [mismatch("document.encoding")] }
        let parts = text.components(separatedBy: "You are refining a specification node in SpecGraph.")
        guard parts.count == 2 else { return [mismatch("document.count")] }
        var issues: [UseFinding] = []
        let headers = parts[0].components(separatedBy: "\n")
        if headers.filter({ $0.hasPrefix("Selected spec node: ") }) != ["Selected spec node: \(id) — \(title)"] ||
            headers.filter({ $0.hasPrefix("Would execute prompt for: ") }) != ["Would execute prompt for: \(id)"] {
            issues.append(mismatch("document.headers"))
        }
        let lines = parts[1].components(separatedBy: "\n")
        let fields = lines.filter { !$0.isEmpty }
        if fields.first != "Spec node ID: \(id)" || fields.filter({ $0.hasPrefix("Spec node ID: ") }).count != 1 {
            issues.append(mismatch("document.id"))
        }
        if fields.dropFirst().first != "Title: \(title)" || fields.filter({ $0.hasPrefix("Title: ") }).count != 1 {
            issues.append(mismatch("document.title"))
        }
        let names = ["Goal:", "Allowed paths:", "Expected outputs:"]
        guard lines.filter(names.contains) == names, let start = lines.firstIndex(of: names[0]),
              let paths = lines.firstIndex(of: names[1]), let end = lines.firstIndex(of: names[2]) else {
            return issues + [mismatch("document.sections")]
        }
        func section(_ from: Int, _ to: Int) -> String {
            lines[(from + 1)..<to].joined(separator: "\n").trimmingCharacters(in: .newlines)
        }
        if section(start, paths) != goal { issues.append(mismatch("document.goal")) }
        if section(paths, end) != "- specs/nodes/\(id).yaml" { issues.append(mismatch("document.allowed_paths")) }
        return issues
    }
}
