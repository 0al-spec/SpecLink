import Foundation

@main
enum Driver {
    enum InputError: Error { case expectedLocalOrAttempt }

    @MainActor
    static func main() {
        do {
            switch Array(CommandLine.arguments.dropFirst()) {
            case ["local"]:
                struct Matrix: Encodable {
                    let gate, video: Int
                    let gateDigest, videoDigest: String
                }
                let matrix = try Matrix(gate: checkGate(), video: checkVideo(),
                                        gateDigest: TicketCheck.passportDigest, videoDigest: VideoCheck.passportDigest)
                FileHandle.standardOutput.write(try JSONEncoder().encode(matrix))
            case ["attempt"]:
                try checkAttempt()
            default:
                throw InputError.expectedLocalOrAttempt
            }
        } catch {
            FileHandle.standardError.write(Data("OutcomeDemo: \(error)\n".utf8))
            exit(1)
        }
    }
}
