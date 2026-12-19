import Foundation

/// JSON decoders can erase duplicate object members. Check the original bytes
/// before interpreting identifiers or source coordinates.
public enum CheckedJSON {
    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try validateUniqueMembers(data)
        return try JSONDecoder().decode(type, from: data)
    }

    public static func validateUniqueMembers(_ data: Data) throws {
        var scanner = Scanner(bytes: Array(data))
        try scanner.value(depth: 0)
        scanner.skipWhitespace()
        guard scanner.index == scanner.bytes.count else { throw Scanner.invalid }
    }

    private struct Scanner {
        static let invalid = Catalog.Problem("Invalid JSON input")
        let bytes: [UInt8]
        var index = 0

        var current: UInt8? { index < bytes.count ? bytes[index] : nil }

        mutating func skipWhitespace() {
            while let byte = current, [0x20, 0x09, 0x0A, 0x0D].contains(byte) { index += 1 }
        }

        mutating func consume(_ byte: UInt8) -> Bool {
            skipWhitespace()
            guard current == byte else { return false }
            index += 1
            return true
        }

        mutating func value(depth: Int) throws {
            guard depth <= 512 else { throw Self.invalid }
            skipWhitespace()
            switch current {
            case 0x7B: try object(depth: depth + 1) // {
            case 0x5B: try array(depth: depth + 1) // [
            case 0x22: _ = try string()
            default:
                // The JSON decoder validates primitive tokens and their types.
                let start = index
                while let byte = current, ![0x2C, 0x5D, 0x7D, 0x20, 0x09, 0x0A, 0x0D].contains(byte) {
                    index += 1
                }
                guard index > start else { throw Self.invalid }
            }
        }

        mutating func object(depth: Int) throws {
            index += 1
            if consume(0x7D) { return }
            var names = Set<String>()
            while true {
                let name = try string()
                guard names.insert(name).inserted else {
                    throw Catalog.Problem("Duplicate JSON member: \(name)")
                }
                guard consume(0x3A) else { throw Self.invalid }
                try value(depth: depth)
                if consume(0x7D) { return }
                guard consume(0x2C) else { throw Self.invalid }
            }
        }

        mutating func array(depth: Int) throws {
            index += 1
            if consume(0x5D) { return }
            while true {
                try value(depth: depth)
                if consume(0x5D) { return }
                guard consume(0x2C) else { throw Self.invalid }
            }
        }

        mutating func string() throws -> String {
            skipWhitespace()
            guard current == 0x22 else { throw Self.invalid }
            let start = index
            index += 1
            while let byte = current {
                index += 1
                if byte == 0x5C {
                    guard current != nil else { throw Self.invalid }
                    index += 1
                } else if byte == 0x22 {
                    // Escaped and unescaped spellings of a member name must compare equally.
                    return try JSONDecoder().decode(String.self, from: Data(bytes[start..<index]))
                }
            }
            throw Self.invalid
        }
    }
}
