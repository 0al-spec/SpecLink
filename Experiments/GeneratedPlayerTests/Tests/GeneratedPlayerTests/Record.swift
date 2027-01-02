import Foundation
import PlayerFixture
import SwiftProofBindings
import Testing

private final class Image {
    // SwiftPM can reuse the same pathname for several different builds.
    static let loaded: (path: String, digest: String)? = {
        #if os(Linux)
        let path = try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/self/exe")
        #else
        let path = Bundle(for: Image.self).executableURL?.path
        #endif
        guard let path, let bytes = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        return (path, SwiftProofNode.digest(of: bytes))
    }()
}

/// Written by the actual test. The runner independently checks its discovered
/// name and terminal xUnit record. A process crash cannot synthesize a pass.
func record(_ key: String, _ criterion: SwiftCriterionAddress, _ scenario: SwiftScenarioAddress,
            _ assertion: Int, _ value: Player.Result, _ oracle: Player.Result) throws {
    let env = ProcessInfo.processInfo.environment
    let directory = try #require(env["PLAYER_RECEIPTS"])
    let run = try #require(env["PLAYER_RUN"])
    let test = try #require(Test.current?.id.description)
    let image = try #require(Image.loaded)
    let receipt = [
        "id": key, "test": test, "image": image.path, "imageDigest": image.digest, "run": run, "fault": Player.fault,
        "revision": criterion.revision, "scenario": scenario.id,
        "criterion": criterion.pointer, "step": scenario.steps[assertion].pointer,
        "expectedPosition": String(oracle.position), "expectedArgument": oracle.argument.description,
        "expectedVerdict": oracle.verdict.rawValue,
        "position": String(value.position), "argument": value.argument.description,
        "verdict": value.verdict.rawValue, "comparison": value == oracle ? "passed" : "failed"
    ]
    let file = URL(fileURLWithPath: directory).appendingPathComponent(key + ".json")
    let data = try JSONEncoder().encode(receipt)
    try data.write(to: file, options: .withoutOverwriting)
    // The parent captures this stream directly from this SwiftPM invocation.
    print("PLAYER_RECEIPT \(run) \(key) \(SwiftProofNode.digest(of: data))")
    #expect(value == oracle, "reviewed oracle \(key) \(run)")
}
