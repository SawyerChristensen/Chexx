//
//  GameStatus.swift
//  HexChess
//
//  Introduced by Phase 3 of REFACTOR_PLAN.md. `GameState.isGameOver()` used to return
//  `(Bool, String)`, where the String was one of "checkmate", "stalemate", "fiftyMoveRule",
//  "threefoldRepetition", "" — or "check by g4, h5", a sentence that `updateGameStatusUI` then
//  took apart with `replacingOccurrences(of: "check by ", with: "")` and a comma split to find
//  out which squares to highlight. The attacking squares were right there before they were
//  formatted into prose; now they stay as squares.
//
//  Built into both the app and the HexChessMessages iMessage extension.
//

import Foundation

/// How a position stands for the side whose turn it is.
public enum GameStatus: Equatable, Sendable {
    /// The game continues and the side to move is not in check.
    case ongoing
    /// The side to move is in check, attacked from these squares.
    case check(from: [Square])
    case checkmate
    case stalemate
    /// Fifty moves by each player with no capture and no pawn move.
    case fiftyMoveRule
    /// The current position has now occurred three times.
    case threefoldRepetition

    public var isGameOver: Bool {
        outcome != nil
    }

    public var isCheck: Bool {
        if case .check = self { return true }
        return false
    }

    /// The squares a check comes from, empty when the side to move is not in check.
    public var checkingSquares: [Square] {
        if case .check(let squares) = self { return squares }
        return []
    }

    /// How the game ended, or nil while it is still playable.
    ///
    /// `winner` needs the side to move, because every terminal status here is defined from that
    /// side's point of view: it is the side that has been checkmated or stalemated.
    public func outcome(sideToMove: PieceColor) -> GameOutcome? {
        switch self {
        case .ongoing, .check:      return nil
        case .checkmate:            return .checkmate(winner: sideToMove.opponent)
        case .stalemate:            return .stalemate(winner: sideToMove.opponent)
        case .fiftyMoveRule:        return .fiftyMoveRule
        case .threefoldRepetition:  return .threefoldRepetition
        }
    }

    /// Whether this status ends the game, independent of who is to move.
    private var outcome: GameOutcome? {
        outcome(sideToMove: .white)
    }
}

/// How a finished game finished.
///
/// Note that **stalemate is not a draw in this game**: the player who delivers it scores 0.75 and
/// the stalemated player 0.25, which is why it carries a winner. Only the fifty-move rule and
/// threefold repetition are true draws.
public enum GameOutcome: Equatable, Sendable {
    case checkmate(winner: PieceColor)
    case stalemate(winner: PieceColor)
    case fiftyMoveRule
    case threefoldRepetition

    public var winner: PieceColor? {
        switch self {
        case .checkmate(let winner), .stalemate(let winner): return winner
        case .fiftyMoveRule, .threefoldRepetition:           return nil
        }
    }

    public var loser: PieceColor? {
        winner?.opponent
    }

    public var isDraw: Bool {
        winner == nil
    }

    /// `color`'s score for Elo purposes: 1/0 for a checkmate, 0.75/0.25 for a stalemate, 0.5 each
    /// for a real draw. These were three separate literals at three `adjustElo` call sites.
    public func score(for color: PieceColor) -> Double {
        switch self {
        case .checkmate(let winner):  return color == winner ? 1.0 : 0.0
        case .stalemate(let winner):  return color == winner ? 0.75 : 0.25
        case .fiftyMoveRule, .threefoldRepetition: return 0.5
        }
    }

    /// The method name the game-over window shows. `GameOverWindow` localizes it, so these have
    /// to stay exactly the strings the string catalog has keys for.
    public var methodName: String {
        switch self {
        case .checkmate:            return "Checkmate"
        case .stalemate:            return "Stalemate"
        case .fiftyMoveRule:        return "Fifty-Move Rule"
        case .threefoldRepetition:  return "Threefold Repetition"
        }
    }
}
