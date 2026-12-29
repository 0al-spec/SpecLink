import CryptoKit
import Foundation

// Only these two declared package resources are visible to the macro.
// The host has already verified the local passport, plan and mapping.
public struct Contract: Decodable {
    public struct Role: Decodable {
        public struct Anchor: Decodable { public let symbol: String }
        public let anchor: Anchor
    }

    public struct Client: Decodable {
        public let decision, consumer, output: Role
        let mappingDigest: String
    }

    public struct Binding: Decodable {
        public struct Reader: Decodable { public let name, interface: String }
        public let inputMember: String
        public let port: Reader
    }

    public let namespace: String
    public let client: Client

    struct Mapping: Decodable {
        struct Client: Decodable { let bind: Binding }
        let client: Client
    }

    public static func load() throws -> (Self, Binding) {
        let decoder = JSONDecoder()
        let catalog = try decoder.decode(Self.self, from: Data(PackageResources.Catalog_json))
        let bytes = Data(PackageResources.mapping_json)
        let stamp = "sha256:" + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        guard stamp == catalog.client.mappingDigest else { throw Failure.mappingDigestMismatch }
        let binding = try decoder.decode(Mapping.self, from: bytes).client.bind
        let roles = catalog.client
        let spellings = [catalog.namespace, roles.decision.anchor.symbol, roles.consumer.anchor.symbol,
                         roles.output.anchor.symbol, binding.inputMember, binding.port.name, binding.port.interface]
        for name in spellings {
            guard name.wholeMatch(of: /[a-zA-Z][a-zA-Z0-9_]*/) != nil else { throw Failure.invalidIdentifier }
        }
        return (catalog, binding)
    }

    enum Failure: Error { case mappingDigestMismatch, invalidIdentifier }
}
