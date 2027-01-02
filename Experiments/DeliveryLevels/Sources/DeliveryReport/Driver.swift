import DeliveryLevels
import Foundation

@main
enum DeliveryReport {
    static func main() {
        var arguments = CommandLine.arguments.dropFirst()
        let lenses = arguments.first == "--lenses"
        if lenses { arguments = arguments.dropFirst() }
        do {
            let files = arguments.map { URL(fileURLWithPath: $0) }
            guard files.count == (lenses ? 4 : 3) else {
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
            let output = JSONEncoder()
            output.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let bytes: Data
            if lenses {
                let report = try PlayerLenses.read(projection: data[0], passport: data[1], policy: data[2], arguments: data[3])
                bytes = try output.encode(report)
            } else {
                bytes = try output.encode(Delivery.evaluate(projection: data[0], passport: data[1], policy: data[2]))
            }
            try FileHandle.standardOutput.write(contentsOf: bytes + Data([10]))
        } catch {
            let reason = lenses ? "invalid or incompatible lens inputs" : String(describing: error)
            FileHandle.standardError.write(Data("delivery-report: \(reason)\n".utf8))
            exit(1)
        }
    }
}
