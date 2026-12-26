import CatalogModel
import Foundation

/// Only an explicit host command runs the operator's SpecGraph checkout.
/// The mapping, passport and workspace cannot select executable code.
struct NativeReader {
    let python: URL
    let specGraph: URL

    func validate(_ path: URL, _ contract: Catalog.Contract) throws {
        try read(path, arguments: [contract.node, contract.scenario], revision: contract.revision)
    }

    func validateTrial(_ path: URL, _ pin: Catalog.Trial) throws {
        try read(path, arguments: [pin.node, pin.scenario, "--trial-state", pin.reviewState.rawValue],
                 revision: pin.revision)
    }

    private func read(_ path: URL, arguments: [String], revision: String) throws {
        guard let script = Bundle.module.url(forResource: "read-native-bdd", withExtension: "py") else {
            throw Catalog.Problem("Missing native BDD adapter")
        }
        let process = Process()
        process.executableURL = python
        process.arguments = ["-I", "-B", script.path, specGraph.path, path.path] + arguments
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let digest = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0,
              digest == Data((revision + "\n").utf8) else {
            throw Catalog.Problem("Native reader rejected the scenario or returned a different source revision")
        }
    }
}
