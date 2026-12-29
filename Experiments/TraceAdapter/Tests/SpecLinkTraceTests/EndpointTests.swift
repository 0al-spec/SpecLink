import Foundation
import SpecificationTrace
@testable import SpecLinkTrace
import Testing

@Test func tamperWithCapturedAssociations() throws {
    let pins = TracePins(run: UUID(), build: UUID(), passport: UUID(), plan: UUID(), operation: UUID())
    let operation = TraceOperation(pins: pins, session: TraceSession(), uses: [11: 1, 12: 1, 13: 1])
    let selection = operation.producer(at: 1).choose({ UInt32(1) }, project: { $0 })
    func call(_ selection: Selection<UInt32>, site: UInt64) {
        let endpoint = operation.use(at: site, journal: Journal(offer: { _ in true }, dropped: { _ in }))
        let identity = Binding<UInt32, UInt32, UInt32>(decision: { $0 }, input: { $0 }, output: { $0 })
        _ = selection.deliver(to: endpoint, through: identity, bind: { $0 }, consume: { $0 }, onAbstention: { 0 })
    }
    call(selection, site: 11)
    call(selection, site: 12)
    let argument = try #require(operation.session.snapshot().records.first { $0.identity.is(ArgumentStage.self) })
    // The third use receives a real argument mark substituted for the selection origin.
    call(Selection(basis: selection.basis, outcome: selection.outcome, origin: .recorded(argument.identity),
                   projection: selection.projection), site: 13)
    let observer = operation.session.invocation()
    var view = operation.close()
    func check(_ site: UInt64) -> AssociationStatus {
        view.review(at: site, under: pins, stage: PlainResolution.self, policy: { _, _ in true })
    }
    #expect(check(13) == .invalidOrigin)
    #expect(check(11) == .linked)
    #expect(check(12) == .linked)
    let sibling = try #require(view.links[12])
    let input = try #require(sibling.samples.first { if case .input = $0.point.link { true } else { false } })
    // Keep the resolution intact but nominate the argument as the native choice.
    view.links[12] = Association(selection, site: 12, sample: input, observer: observer)
    #expect(check(12) == .invalidCall)
    #expect(check(11) == .linked)
    // Repeat the native choice, with one real association copied onto its sibling.
    view.links[12] = view.links[11]
    #expect(check(11) == .replay)
    #expect(check(12) == .replay)
}
