import HexChessCore

/// Which achievements a move or an ending earns, worked out from the game alone. 2.0's version of
/// `AchievementRules`, which reads 1.x's position and stays until online play moves over.
///
/// Pure functions, so every condition is testable without playing a game that earns it.
enum EarnedAchievements {
    /// Achievements earned by the move just played.
    ///
    /// - Parameters:
    ///   - game: the game after the move.
    ///   - players: who plays each side. Achievements go to the people here, never to the CPU.
    static func afterMove(_ record: MoveRecord, in game: Game, players: Players) -> [AchievementID] {
        let mover = record.piece.side
        let isRoyal = game.variant.kind(withID: record.piece.kind)?.isRoyal == true
        var earned: [AchievementID] = []

        if players[mover] == .person {
            if isRoyal && game.records.filter({ $0.piece.side == mover }).count == 1 {
                earned.append(.hexpectTheUnexpected)
            }
            if let promotion = record.move.promotion {
                earned.append(.hextraPower)
                if promotion == .knight { earned.append(.hexcalibur) }
            }
            if game.tally.promotions(by: mover) >= 3 { earned.append(.hexceptionalMorale) }
            // Every tile landed on at least once, by either side.
            if game.tally.visited.count == game.board.cellCount { earned.append(.hexplorer) }
            // Fifty moves each.
            if game.records.count > 100 { earned.append(.hexhausted) }
        }

        // The king all the way to where the other king started. Anyone's but the CPU's, so either
        // player of a pass-and-play game can earn it.
        if players[mover] != .cpu, isRoyal,
           record.move.to == Position(game.variant).royalCell(of: mover.opponent) {
            earned.append(.hexpedition)
        }
        return earned
    }

    /// Achievements earned by how the game ended, for the board alone. Those that depend on who
    /// was playing are `forWinning`.
    static func atEnd(_ outcome: Outcome, in game: Game, players: Players) -> [AchievementID] {
        guard let winner = outcome.winner else { return [] }
        let loser = winner.opponent
        let position = game.position
        let localUserWon = players[winner] == .person
        var earned: [AchievementID] = []

        switch outcome {
        case .checkmate:
            // The loser down to a bare king.
            if position.pieces(of: loser).count == 1 { earned.append(.hexecutioner) }

            // The kings finished one tile from facing each other: there is a tile both could
            // step to, were it not for check.
            let winnerReach = kingReach(of: winner, in: position)
            let loserReach = kingReach(of: loser, in: position)
            if !winnerReach.isDisjoint(with: loserReach) { earned.append(.hextremeMeasures) }

            if localUserWon {
                // Put in check three times along the way. Checkmate is not counted.
                if game.tally.timesInCheck(winner) >= 3 { earned.append(.greatHexcape) }
                // Every piece the winner started with is still on the board.
                if position.pieces(of: winner).count == Position(game.variant).pieces(of: winner).count {
                    earned.append(.tacticalHexcellence)
                }
                // Smothered: the king's own pieces fill every tile it could step to, and a knight
                // gives the mate.
                if loserReach.isEmpty, position.checkers.contains(where: { position[$0]?.kind == .knight }) {
                    earned.append(.hexclusionZone)
                }
            }

        case .stalemate:
            // For delivering it, whether the variant scores it as a win (Gliński's, at three
            // quarters) or a draw.
            if localUserWon { earned.append(.unHexcitingFinish) }

        case .quietMoveLimit, .repetition, .resignation, .agreement:
            // Nothing for how a game given up stood on the board: the winner did not finish it.
            break
        }
        return earned
    }

    /// Achievements for winning at all, which depend on who lost. A stalemate is a win where the
    /// variant scores it as one.
    static func forWinning(_ outcome: Outcome, in variant: Variant, players: Players) -> [AchievementID] {
        guard let winner = variant.winner(of: outcome), players[winner] == .person else { return [] }
        var earned: [AchievementID] = [.hexceptionalWin]
        switch players[winner.opponent] {
        case .cpu:
            if case .checkmate = outcome { earned.append(.hexMachina) }
        case .remote:
            // Online, whoever joins a game plays White and whoever made it Black: "Win a joined
            // game", or a game someone joined, which earns Friendly Hexchange when they join.
            earned.append(winner == .white ? .hexceededHexpectations : .friendlyHexchange)
        case .person:
            break
        }
        return earned
    }

    /// Names a side's first move, for Hexperimenter's count of different winning openings. The tile
    /// numbers are 1.x's, so openings counted by 1.x and by 2.0 are counted once.
    static func openingKey(of side: Side, in game: Game) -> String? {
        guard let first = game.records.first(where: { $0.piece.side == side }) else { return nil }
        return "\(first.move.from.index)-\(first.move.to.index)"
    }

    /// Where a side's king could step, were check no matter. Tiles its own pieces hold are not
    /// among them.
    private static func kingReach(of side: Side, in position: Position) -> Set<Cell> {
        guard let king = position.royalCell(of: side) else { return [] }
        return Set(position.reach(from: king))
    }
}
