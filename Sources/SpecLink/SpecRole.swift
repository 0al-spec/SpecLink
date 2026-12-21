/// A generated declaration for one role of a local observed-use profile.
/// Stage types distinguish a decision from its argument and returned value.
public struct SpecRole<Stage>: Sendable {
    public let elementID, probeID, field, catalogDigest: String

    public init(elementID: String, probeID: String, field: String, catalogDigest: String) {
        self.elementID = elementID
        self.probeID = probeID
        self.field = field
        self.catalogDigest = catalogDigest
    }

    public func eventID(for reference: DecisionReference<Stage>) -> String {
        reference.eventID.uuidString
    }
}
