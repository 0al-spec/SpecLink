import Foundation

@main
enum Driver {
    enum InputError: Error { case expectedLocalAttemptOrCatalog }

    @MainActor
    static func main() {
        do {
            switch Array(CommandLine.arguments.dropFirst()) {
            case ["catalog"]:
                let catalog = ["gate": GateBinding.perform.catalogDigest,
                               "resume": ResumePosition.perform.catalogDigest]
                FileHandle.standardOutput.write(try JSONEncoder().encode(catalog))
            case ["local"]:
                struct Matrix: Encodable {
                    let gate, video, videoSequences: Int
                    let gateDigest, videoDigest: String
                }
                let matrix = try Matrix(gate: checkGate(), video: checkVideo(),
                                        videoSequences: checkVideoSequence(),
                                        gateDigest: GateBinding.passportDigest, videoDigest: ResumePosition.passportDigest)
                FileHandle.standardOutput.write(try JSONEncoder().encode(matrix))
            case ["attempt"]:
                try checkAttempt()
            default:
                throw InputError.expectedLocalAttemptOrCatalog
            }
        } catch {
            FileHandle.standardError.write(Data("OutcomeDemo: \(error)\n".utf8))
            exit(1)
        }
    }
}
