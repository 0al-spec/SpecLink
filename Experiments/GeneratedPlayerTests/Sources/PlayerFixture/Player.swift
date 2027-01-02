// A pure model. Neither a numeric sample nor a scripted slot witnesses a display.
public enum Player {
    public enum PlayerTime { case unknownTime, known(Int) }
    public enum Argument: Equatable, Sendable {
        case comparatorOnly
        case play(Int)

        public var description: String {
            switch self {
            case .comparatorOnly: "comparatorOnly"
            case .play(let value): String(value)
            }
        }
    }

    public struct Result: Equatable, Sendable {
        public let position: Int
        public let argument: Argument
        public let verdict: Verdict

        public init(_ position: Int, _ argument: Argument, _ verdict: Verdict) {
            self.position = position
            self.argument = argument
            self.verdict = verdict
        }
    }

    public enum Verdict: String, Sendable { case met, violated, unknown }
    public enum Fault: String, Sendable { case control, strict, anyMatch, forgetZero, ignoreVideo, closeLoss }
    public static var fault: String { seed.rawValue }
    public enum Slot { case video(Int), other(Int), lost }

    public static func compare(_ value: Int, to position: Int) -> Verdict {
        let deviation = abs(value - position)
        return (seed == .strict ? deviation < 500 : deviation <= 500) ? .met : .violated
    }

    public static func resume(saved: Int, remembered: PlayerTime, slots: [Slot]) -> Result {
        let position: Int
        switch remembered {
        case .unknownTime: position = saved
        case .known(let time):
            position = seed == .forgetZero && time == 0 ? saved : time
        }
        let argument = position
        func judge(_ slot: Slot) -> Verdict {
            switch slot {
            case .lost: return seed == .closeLoss ? .met : .unknown
            case .other(let value) where seed == .ignoreVideo: return compare(value, to: position)
            case .other: return .violated
            case .video(let value): return compare(value, to: position)
            }
        }
        let verdict = seed == .anyMatch && slots.contains(where: { judge($0) == .met })
            ? Verdict.met : slots.first.map(judge) ?? .unknown
        return Result(position, .play(argument), verdict)
    }
}
