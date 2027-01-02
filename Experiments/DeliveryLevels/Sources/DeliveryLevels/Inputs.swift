import Crypto
import Foundation

extension Delivery {
    package static func digest(_ data: Data) -> String {
        "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Check the reviewed declaration before extracting the inventory. The local
    /// policy does not reinterpret the probe levels in this draft.
    static func inventory(_ data: Data) throws -> [String] {
        guard digest(data) == reviewedPassport else {
            throw DeliveryError("restore the reviewed PlayerResume passport 0.1.1")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let passport = try decoder.decode(Passport.self, from: data)
        let elements = passport.spec.implementation.elements
        let binding = passport.spec.implementation.bindings.first { $0.id == "resume-position" }
        let anchor = elements.first { $0.id == "resume" }?.anchors.first
        guard binding?.acceptanceCriteriaIds == [position], binding?.elementIds.contains("resume") == true,
              anchor?.symbol == "Player.resume(run:present:)", anchor?.path == "Experiments/PlayerResume/Sources/PlayerResume/Player.swift" else {
            throw DeliveryError("missing source binding for \(position)")
        }
        return passport.spec.intent.acceptanceCriteria.map(\.id)
    }

    /// Projections and policies are closed inputs. Codable alone would discard
    /// unknown members and collapse repeated names such as two conflicting flags.
    static func read<T: Codable>(_ type: T.Type, from data: Data) throws -> T {
        let value = try JSONDecoder().decode(type, from: data)
        let approved = try JSONEncoder().encode(value)
        guard let input = try JSONSerialization.jsonObject(with: data) as? NSDictionary,
              let projection = try JSONSerialization.jsonObject(with: approved) as? NSDictionary,
              input == projection, memberCount(data) == memberCount(approved) else {
            throw DeliveryError("unexpected, duplicated or noncanonical fields in \(type)")
        }
        return value
    }

    private static func memberCount(_ data: Data) -> Int {
        var quoted = false, escaped = false, count = 0
        for byte in data {
            if escaped { escaped = false }
            else if quoted && byte == 92 { escaped = true }
            else if byte == 34 { quoted.toggle() }
            else if byte == 58 && !quoted { count += 1 }
        }
        return count
    }
}

private struct Passport: Decodable {
    struct Spec: Decodable {
        struct Intent: Decodable {
            struct Criterion: Decodable { let id: String }
            let acceptanceCriteria: [Criterion]
        }
        struct Implementation: Decodable {
            struct Binding: Decodable { let id: String; let acceptanceCriteriaIds, elementIds: [String] }
            struct Element: Decodable {
                struct Anchor: Decodable { let path, symbol: String }
                let id: String
                let anchors: [Anchor]
            }
            let elements: [Element]
            let bindings: [Binding]
        }
        let intent: Intent
        let implementation: Implementation
    }
    let spec: Spec
}
