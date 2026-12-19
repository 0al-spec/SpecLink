import SpecLink
import Testing

public struct Verifies: TestTrait {
    public let obligation: TestObligation
}

public extension Trait where Self == Verifies {
    static func verifies(_ obligation: TestObligation) -> Self {
        Self(obligation: obligation)
    }
}
