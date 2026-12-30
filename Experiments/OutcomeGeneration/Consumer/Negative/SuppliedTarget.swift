import Admission

@MainActor
func forbidden(_ player: Player) throws {
    let _ = Player(apiMS: 42_000, expectedMS: 0)
}
