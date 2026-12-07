import HexChessCore

/// Chooses the puzzles to ship from all that the games held.
///
/// As Lichess does, a puzzle whose solver is ahead in material is left out: the game is won
/// whatever is played, and the mate is a formality. Then one puzzle a game, so that a year of
/// them is a year of different positions, and of those the most interesting.
struct PuzzlePicker {
    /// How many to pick.
    var count: Int
    /// Of every hundred, how many are mates in three. The rest are mates in two.
    var threes: Int
    /// The most the solver's pieces may be worth over the defender's, in pawns.
    var lead: Int
    var seed: Int

    func pick(from found: [PuzzleRecord]) -> [PuzzleRecord] {
        // The threes first, which are the rarer; then twos from the games not yet used. Twos make
        // up for any threes there were not.
        let candidates = found.filter(qualifies)
        let long = best(of: candidates.filter { $0.mateIn == 3 }, count * threes / 100)
        let used = Set(long.map(\.source.game))
        let short = best(
            of: candidates.filter { $0.mateIn == 2 && !used.contains($0.source.game) }, count - long.count)

        // Spread the threes evenly through the year, in no order within each length: the best
        // are not all in January.
        var random = SeededGenerator(seed: UInt64(seed))
        var longLeft = long.shuffled(using: &random)[...]
        var shortLeft = short.shuffled(using: &random)[...]
        let total = long.count + short.count
        return (0..<total).compactMap { day in
            let isLongDay = (day + 1) * long.count / total > day * long.count / total
            return isLongDay ? longLeft.popFirst() ?? shortLeft.popFirst() : shortLeft.popFirst() ?? longLeft.popFirst()
        }
    }

    /// The most interesting puzzle of each game, then the most interesting `wanted` of those.
    /// Equally interesting puzzles keep the order their games were played in.
    private func best(of candidates: [PuzzleRecord], _ wanted: Int) -> [PuzzleRecord] {
        var byGame: [Int: PuzzleRecord] = [:]
        for record in candidates {
            if let kept = byGame[record.source.game], interest(kept) >= interest(record) { continue }
            byGame[record.source.game] = record
        }
        // Two games may follow one opening to the same position.
        var seen: Set<String> = []
        let distinct = byGame.keys.sorted().compactMap { byGame[$0] }.filter { record in
            seen.insert("\(record.sideToMove) \(record.position.white) / \(record.position.black)").inserted
        }
        let ranked = distinct.enumerated()
            .sorted { (interest($0.element), -$0.offset) > (interest($1.element), -$1.offset) }
        return ranked.prefix(max(0, wanted)).map(\.element)
    }

    /// Worth setting at all: the solver is not ahead, and has moves to choose between.
    private func qualifies(_ record: PuzzleRecord) -> Bool {
        record.difficulty.lead <= lead && record.difficulty.choices >= 10
    }

    /// Higher is the better puzzle: moves that are hard to see, among others that tempt.
    private func interest(_ record: PuzzleRecord) -> Int {
        let traits = record.difficulty
        var points = 0
        // A move that neither checks nor takes is the rarest and the hardest; a piece given up
        // is the prettiest, and one only offered nearly so.
        points += 5 * traits.quietMoves
        points += 4 * traits.sacrifices
        if traits.keyIsOffered, traits.sacrifices == 0 { points += 2 }
        // Taking something is what a player tries first anyway, the queen above all; and so is
        // promoting a pawn, which `MoveText` writes with an equals sign.
        if traits.keyTakes > 0 { points -= 1 + traits.keyTakes / 2 }
        if record.solutionMoves.first?.contains("=") == true {
            points -= 3
        } else if traits.keyPiece != "Q" {
            // Most mates start with the queen: any other piece is a change.
            points += 2
        }
        // Other checks to look at, and a defender with a choice of replies.
        points += min(traits.tries, 6)
        points += min(traits.defences, 4)
        // Behind in material, the mate is the only way to win.
        points += min(max(-traits.lead, 0), 6) / 2
        // A full board over a bare ending.
        points += min(traits.defenderMaterial, 20) / 5
        return points
    }
}
