import Admission

@MainActor
func forbidden(_ player: Player) throws {
    let _: Bool = try player.resume()
}
