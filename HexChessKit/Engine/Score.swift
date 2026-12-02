/// How good a position is for the side to move, in hundredths of a pawn.
package enum Score {
    static let mate = 30_000
    static let infinity = 32_000
    /// Any score beyond this is a forced mate.
    static let surelyMate = 29_000
    static let draw = 0

    /// Being mated this many moves into the search. A later mate is less bad.
    static func mated(ply: Int) -> Int { -mate + ply }

    static func fromNode(_ score: Int, ply: Int) -> Int {
        if score > surelyMate { return score + ply }
        if score < -surelyMate { return score - ply }
        return score
    }

    static func toNode(_ score: Int, ply: Int) -> Int {
        if score > surelyMate { return score - ply }
        if score < -surelyMate { return score + ply }
        return score
    }

    /// What a result between 0 and 1 is worth. Giving stalemate in Gliński's game scores 0.75,
    /// which makes it worth two pawns.
    package static func forResult(_ result: Double) -> Int { Int((result - 0.5) * 800) }
}
