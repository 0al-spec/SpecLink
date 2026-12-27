import Foundation
import SpecEvidence

/// DeliveryReader PASSPORT PLAN PLAN_SHA256 JOURNAL
@main
enum DeliveryReader {
    private enum InputError: Error { case unreadable }

    static func main() {
        let args = CommandLine.arguments
        guard args.count == 5 else { fail("Usage: DeliveryReader PASSPORT PLAN PLAN_SHA256 JOURNAL") }
        func bytes(_ index: Int) throws -> Data {
            do { return try Data(contentsOf: URL(fileURLWithPath: args[index])) }
            catch { throw InputError.unreadable }
        }
        do {
            let report = try ReceiverPlan.review(passport: bytes(1), plan: bytes(2), digest: args[3],
                                                 journal: { try bytes(4) })
            var output = try report.json()
            output.append(0x0A)
            FileHandle.standardOutput.write(output)
        } catch InputError.unreadable {
            fail("Cannot read delivery input.")
        } catch {
            fail("Invalid delivery evidence.")
        }
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}
