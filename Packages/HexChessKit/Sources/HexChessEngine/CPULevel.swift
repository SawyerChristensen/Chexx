/// How hard the CPU tries.
public struct CPULevel: Hashable, Sendable, Identifiable {
    /// Permanent: appears in saved games.
    public let id: String
    /// Moves ahead, counting each side's.
    public let depth: Int
    public let thinkingTime: Duration
    /// The chance, out of 100, of overlooking any one move.
    public let carelessness: Int

    public init(id: String, depth: Int, thinkingTime: Duration, carelessness: Int) {
        self.id = id
        self.depth = depth
        self.thinkingTime = thinkingTime
        self.carelessness = carelessness
    }

    // Set with `hexchess levels`, so that each gives away half as much as the one before or less.
    // Easy is a little stronger than what 1.x called Extra Hard.
    public static let easy = CPULevel(
        id: "easy", depth: 1, thinkingTime: .seconds(1), carelessness: 95)
    public static let medium = CPULevel(
        id: "medium", depth: 2, thinkingTime: .seconds(1), carelessness: 85)
    public static let hard = CPULevel(
        id: "hard", depth: 3, thinkingTime: .seconds(2), carelessness: 50)
    public static let extraHard = CPULevel(
        id: "extraHard", depth: 60, thinkingTime: .seconds(2), carelessness: 0)

    public static let all = [easy, medium, hard, extraHard]
    public static func withID(_ id: String) -> CPULevel? { all.first { $0.id == id } }
}
