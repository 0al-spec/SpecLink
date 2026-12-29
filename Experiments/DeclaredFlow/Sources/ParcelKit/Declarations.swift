import SpecLink

@attached(member, names: arbitrary)
@attached(peer, names: named(dispatch))
macro DeclaredObject<C>(_ catalog: C.Type) =
    #externalMacro(module: "DeclarationMacros", type: "Owner")

@attached(peer)
macro Consumes<I, D>(_ role: SpecRole<DecisionPoint.Argument>, input: KeyPath<I, D>) =
    #externalMacro(module: "DeclarationMacros", type: "RoleCheck")

@attached(peer)
macro Produces(_ role: SpecRole<DecisionPoint.Result>) =
    #externalMacro(module: "DeclarationMacros", type: "RoleCheck")
