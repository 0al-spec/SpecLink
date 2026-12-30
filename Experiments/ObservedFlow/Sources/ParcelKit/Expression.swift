import CryptoKit
import Foundation
import SpecLink

@freestanding(expression)
macro observed<C, Q, D: RawRepresentable<UInt32>, B, I, H, O: RawRepresentable<UInt32>>(
    _ catalog: C.Type,
    decision: @Sendable (Q) -> D,
    bind: @Sendable (B) -> (D) throws -> I,
    consumer: @Sendable (I) -> H,
    output: @Sendable (H) -> O,
    input: KeyPath<I, D> & Sendable
) -> ObservedFlow<Q, D, B, I, H, O> =
    #externalMacro(module: "ObservationMacros", type: "Observed")
