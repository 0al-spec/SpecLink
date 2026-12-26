import CatalogModel
import Foundation
import SpecEvidence
import Testing

private func flowInputs() throws -> (catalog: Data, mapping: Data) {
    let root = fixtureRepository.appendingPathComponent("Examples/RouteObservation")
    func read(_ name: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent(name)) }
    let mapping = try read("mapping.json")
    let bytes = try CatalogProjection.local(passport: read("passport.json"), plan: read("plan.json"), mapping: mapping)
    return (bytes, mapping)
}

@Test
func flowEmissionRequiresTheExactMappingAndBindsAllThreeAnchors() throws {
    let input = try flowInputs()
    let catalog = try Catalog.read(input.catalog)
    let source = try catalog.decisionAdapter(mapping: input.mapping)
    #expect(source.contains("`chooseRoute`(_request)"))
    #expect(source.contains("`renderRoute`(`receiveRoute`($0))"))
    #expect(source.contains(catalog.digest))
    #expect(source.contains("decision_event_id"))
    #expect(source.contains("consumer_event_id"))
    let altered = try changing(input.mapping, "client.inputLink", to: "unrelated_event")
    for stale in [altered, input.mapping + Data([10])] {
        #expect(throws: Catalog.Problem.self) { try catalog.decisionAdapter(mapping: stale) }
    }
}

@Test(arguments: ["receive(_:)", "receive.route", "receive`()", "receive\nrun", "1receive", "observe", "fields"])
func flowEmissionRejectsUnsupportedSourceReferences(_ symbol: String) throws {
    let input = try flowInputs()
    let bytes = try changing(input.catalog, "client.consumer.anchor.symbol", to: symbol)
    let catalog = try Catalog.read(bytes)
    #expect(throws: Catalog.Problem.self) { try catalog.decisionAdapter(mapping: input.mapping) }
}
