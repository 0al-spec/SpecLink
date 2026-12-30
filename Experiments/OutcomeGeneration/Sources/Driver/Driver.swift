import Admission
import Foundation

@main
enum Driver {
    enum InputError: Error { case expectedLocalAttemptOrCatalog }

    @MainActor
    static func main() {
        do {
            switch Array(CommandLine.arguments.dropFirst()) {
            case ["catalog"]:
                FileHandle.standardOutput.write(try JSONEncoder().encode(demoCatalog.sites))
            case ["local"]:
                struct Matrix: Encodable {
                    let gate, video, videoSequences: Int
                    let gateDigest, videoDigest: String
                }
                let matrix = try Matrix(gate: checkGate(), video: checkVideo(),
                                        videoSequences: checkVideoSequence(),
                                        gateDigest: demoCatalog.gateDigest, videoDigest: demoCatalog.videoDigest)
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
