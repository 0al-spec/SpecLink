import SpecLink

public protocol PassReading: Sendable {
    func isValid(_ pass: Int) -> Bool
}

@SpecObject(LaneSpec.choose)
public struct ChooseLane: Sendable {
    public func callAsFunction(_ pass: Int) -> String {
        deps.pass.isValid(pass) ? "priority" : "standard"
    }
}

public func bindLane(_ lane: String) -> String { lane }
public func showLane(_ lane: String) -> String { lane }
