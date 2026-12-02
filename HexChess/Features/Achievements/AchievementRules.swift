//
//  AchievementRules.swift
//  HexChess
//
//  Introduced by Phase 3 of REFACTOR_PLAN.md.
//
//  These conditions were twenty-odd `if` statements threaded through the 535 lines of
//  `GameScene.finalizeMove`, each one followed by an unlock and a Game Center report, sitting
//  between a Firestore write and a sound effect. Being inside an `SKScene` method meant none of
//  them could be tested; the only way to find out whether "win without losing a piece" was right
//  was to win a game without losing a piece.
//
//  They are pure functions of the move and the resulting position now, so they can be.
//
//  Not every achievement lives here. The ones that depend on *who is playing* rather than on the
//  board — Hex Machina (beat the CPU), Hexceeded Hexpectations and Friendly Hexchange (which side
//  of an online game you are on), Hexceptional Win — stay with the scene, which is what knows the
//  game mode and the local player's identity.
//

import Foundation
import HexChessKit

enum AchievementRules {

    /// Achievements earned by the move just played.
    ///
    /// - Parameters:
    ///   - context: what the move did.
    ///   - state: the position *after* the move, with the side to move already flipped.
    ///   - moverIsLocalUser: whether the mover is the person holding the device. Achievements are
    ///     never awarded for the CPU's or a remote opponent's play.
    ///   - moverIsCPU: whether the mover is the CPU. Hexpedition uses this rather than
    ///     `moverIsLocalUser` because in pass-and-play both colours are the local user, and the
    ///     original rule was "not the CPU" rather than "is me".
    static func afterMove(
        _ context: MoveContext,
        in state: GameState,
        moverIsLocalUser: Bool,
        moverIsCPU: Bool
    ) -> [AchievementID] {
        var earned: [AchievementID] = []
        let mover = context.mover

        if moverIsLocalUser {
            // Opening with the king, of all the pieces available.
            if context.wasMoversFirstMove && context.piece.type == .king {
                earned.append(.hexpectTheUnexpected)
            }

            // Three promotions in one game.
            if state.promotionCount(for: mover) >= 3 {
                earned.append(.hexceptionalMorale)
            }

            // Every tile on the board landed on at least once this game, by either player.
            if state.visitedTileIndices.count == GameState.tileCount {
                earned.append(.hexplorer)
            }

            // "Turns" counted as each player's move, so 100 is 50 apiece.
            if state.turnCount > 100 {
                earned.append(.hexhausted)
            }
        }

        // Marching the king all the way to the opposing king's starting square. Unlocks for either
        // player in pass-and-play, which is why this is gated on the CPU rather than on the local
        // user.
        if !moverIsCPU, context.piece.type == .king, context.move.to == farCornerTarget(for: mover) {
            earned.append(.hexpedition)
        }

        return earned
    }

    /// The square a king has to reach for Hexpedition: the opposing king's starting square.
    private static func farCornerTarget(for color: PieceColor) -> Square {
        color == .white ? "g10" : "g1"
    }

    /// Achievements earned by how the game ended.
    ///
    /// - Parameters:
    ///   - state: the final position. `inout` because the two king-mobility rules below ask the
    ///     move generator for pseudo-legal moves, and it takes the position `inout`; nothing here
    ///     changes it.
    ///   - localUserWon: whether the person holding the device is the winner.
    static func atGameEnd(
        outcome: GameOutcome,
        in state: inout GameState,
        localUserWon: Bool
    ) -> [AchievementID] {
        guard let winner = outcome.winner, let loser = outcome.loser else {
            // A real draw earns nothing: nobody won, so no win is recorded either.
            return []
        }

        var earned: [AchievementID] = []

        switch outcome {
        case .checkmate:
            // Checkmate with the loser down to a bare king.
            let loserPieces = state.getPieces(for: loser)
            let loserNonKingPieces = loserPieces.filter { $0.type != .king }
            if loserNonKingPieces.isEmpty && loserPieces.count == 1 {
                earned.append(.hexecutioner)
            }

            // The two kings' pseudo-legal moves overlap, i.e. they finished within one square of
            // facing each other.
            let winnerKingSquare = winner == .white ? state.whiteKingPosition : state.blackKingPosition
            let loserKingSquare = loser == .white ? state.whiteKingPosition : state.blackKingPosition
            let loserKingMoves = MoveGenerator.validMoves(for: loser, type: .king, at: loserKingSquare, in: &state, skipKingCheck: true)
            let winnerKingMoves = MoveGenerator.validMoves(for: winner, type: .king, at: winnerKingSquare, in: &state, skipKingCheck: true)
            if !Set(loserKingMoves).intersection(Set(winnerKingMoves)).isEmpty {
                earned.append(.hextremeMeasures)
            }

            if localUserWon {
                // Won despite having been put in check at least three times along the way. The
                // mating check isn't counted — the winner isn't in check at checkmate.
                if state.timesPutInCheck(winner) >= 3 {
                    earned.append(.greatHexcape)
                }

                // Checkmate without losing a single piece: the winner still has everything it
                // started with.
                if state.getPieces(for: winner).count == GameState.startingPieceCountPerSide {
                    earned.append(.tacticalHexcellence)
                }

                // Smothered mate: the mated king has no pseudo-legal destination at all, and the
                // piece giving check is a knight. The king generator already drops squares held by
                // the king's own colour, so an empty list means every neighbouring tile is occupied
                // by a friendly piece — smothered, rather than merely hemmed in by attacked squares,
                // which would still appear here because these are pseudo-legal moves.
                if loserKingMoves.isEmpty,
                   MoveGenerator.checkingPiece(against: loser, in: state)?.type == .knight {
                    earned.append(.hexclusionZone)
                }
            }

        case .stalemate:
            // Stalemate is a win in this game (0.75/0.25), so "deliver a stalemate" means being
            // the winner of a stalemate-ended game.
            if localUserWon {
                earned.append(.unHexcitingFinish)
            }

        case .fiftyMoveRule, .threefoldRepetition:
            break
        }

        return earned
    }
}
