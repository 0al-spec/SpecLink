import DeliveryLevels
import Foundation

@main
enum DeliveryReport {
    static func main() {
        do {
            let files = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0) }
            guard files.count == 3 else {
                throw DeliveryError("usage: delivery-report <projection.json> <passport.json> <policy.json>")
            }
            let data = try files.map { file -> Data in
                let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                guard values.isRegularFile == true, values.isSymbolicLink == false,
                      let size = values.fileSize, size <= 1_048_576 else {
                    throw DeliveryError("expected a regular file up to 1 MiB: \(file.lastPathComponent)")
                }
                return try Data(contentsOf: file)
            }
            let report = try Delivery.evaluate(projection: data[0], passport: data[1], policy: data[2])
            let output = JSONEncoder()
            output.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            try FileHandle.standardOutput.write(contentsOf: output.encode(report) + Data([10]))
        } catch {
            FileHandle.standardError.write(Data("delivery-report: \(error)\n".utf8))
            exit(1)
        }
    }
}
