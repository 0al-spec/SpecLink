import CatalogModel
import Foundation

/// Only an explicit host command runs the operator's SpecGraph checkout.
/// The mapping, passport and workspace cannot select executable code.
struct NativeReader {
    let python: URL
    let specGraph: URL

    func validate(_ path: URL, _ contract: Catalog.Contract) throws {
        try read(path, contract, trial: false)
    }

    func validateTrial(_ path: URL, _ pin: Catalog.Contract) throws {
        try read(path, pin, trial: true)
    }

    private func read(_ path: URL, _ contract: Catalog.Contract, trial: Bool) throws {
        guard let script = Bundle.module.url(forResource: "read-native-bdd", withExtension: "py") else {
            throw Catalog.Problem("Missing native BDD adapter")
        }
        let process = Process()
        process.executableURL = python
        process.arguments = ["-I", "-B", script.path, specGraph.path, path.path, contract.node, contract.scenario]
        if trial { process.arguments?.append("--specified-trial") }
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let digest = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0,
              digest == Data((contract.revision + "\n").utf8) else {
            throw Catalog.Problem("Native reader rejected the scenario or returned a different source revision")
        }
    }
}
