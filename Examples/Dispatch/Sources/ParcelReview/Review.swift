import Foundation
import SpecEvidence

/// Trusted client code knows how service names map to the printer's vocabulary.
private let serviceNames: Set<String> = ["standard", "express"]

@main
enum Review {
    static func main() {
        do {
            let arguments = Array(CommandLine.arguments.dropFirst())
            guard arguments.count == 2 else {
                throw Failure("Usage: parcel-review DECLARATIONS OPERATION")
            }
            let declarations = URL(fileURLWithPath: arguments[0])
            let operation = URL(fileURLWithPath: arguments[1])
            let profile = LocalUseProfile(name: "parcel_label_v1",
                decision: .init(element: "choose", name: "chosen_service", display: serviceNames),
                consumer: .init(element: "render", name: "received_service", display: serviceNames),
                output: .init(element: "mark", name: "printed_mark", display: ["STANDARD", "EXPRESS"]) {
                    expected, actual in serviceNames.contains(expected) && actual == expected.uppercased()
                })
            let report = try UseVerifier.local(profile: profile,
                passport: Data(contentsOf: declarations.appendingPathComponent("passport.json")),
                usePlan: Data(contentsOf: declarations.appendingPathComponent("plan.json")),
                request: Data(contentsOf: operation.appendingPathComponent("request.json"))) {
                    let folder = operation.appendingPathComponent("events")
                    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
                    return try names.sorted().map { try Data(contentsOf: folder.appendingPathComponent($0)) }
                }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            FileHandle.standardOutput.write(try encoder.encode(report) + Data([10]))
        } catch {
            FileHandle.standardError.write(Data("parcel-review: \(error)\n".utf8))
            exit(1)
        }
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
