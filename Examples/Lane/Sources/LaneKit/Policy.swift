/// The same application rule runs before and after the team adds a passport binding.
public func laneFor(valid: Bool) -> String { valid ? "priority" : "standard" }
