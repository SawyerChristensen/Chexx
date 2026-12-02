//
//  GameSession.swift
//  HexChess
//
//  Introduced by Phase 3 of REFACTOR_PLAN.md: the engine, lifted out of GameScene.
//
//  `GameScene.finalizeMove` was 535 lines taking ten positional parameters, and inside it board
//  mutation, achievement checks, a Firestore write, Elo arithmetic, a sound effect, a Live
//  Activity update and a file save were interleaved line by line. None of it could run without a
//  SpriteKit scene, so none of it could be tested.
//
//  What a move *does to the position* now lives here, and `apply(_:)` reports what happened as
//  `[SessionEvent]`. Everything that used to be mixed in with it — achievements, audio, haptics,
//  networking, persistence, Elo, the Live Activity, the game-over sheet — reacts to those events
//  from the scene instead.
//

import Foundation
import HexChessKit
import Observation

/// What one move did, as the position sees it. Carries the facts observers used to recompute by
/// re-reading the board.
struct MoveContext: Equatable, Sendable {
    let move: Move
    /// The piece standing on `move.to` once the move has landed — already promoted, if it promoted.
    let piece: Piece
    /// Something was taken. Read before the destination is overwritten, since the capture is
    /// implicit in that assignment and cannot be recovered afterwards. (An en passant capture
    /// leaves the destination empty, but it is a pawn move, which resets the clock regardless.)
    let wasCapture: Bool
    let wasPromotion: Bool
    /// This was the mover's very first move of the game.
    let wasMoversFirstMove: Bool
    /// Set when a pawn's double step left it open to en passant capture.
    let enPassantTarget: Square?
    /// The square an en passant capture emptied — not `move.to`, which is the square the
    /// capturing pawn landed on. nil for every other move.
    let enPassantCapture: Square?

    var mover: PieceColor { piece.color }
}

/// Something the position did in response to a move.
///
/// Deliberately a short list. Events say what happened on the board; they do not enumerate
/// achievements, which `AchievementRules` derives from the move and the resulting state.
///
/// 1.x's. Not called `GameEvent`, because a type in the app would hide `HexChessCore`'s of that
/// name from every file in it, and the new game screen uses that one.
enum SessionEvent: Equatable, Sendable {
    /// A move landed. Always the first event of an `apply(_:)`.
    case moved(MoveContext)
    /// The side now to move is in check, attacked from these squares.
    case check(PieceColor, from: [Square])
    /// The game is over.
    case ended(GameOutcome)
}

/// Owns the position and is the only thing that moves pieces on it.
///
/// `@MainActor` because `GameScene` drives it from the main thread and the CPU search hands its
/// chosen move back there. The search itself works on its own copy of `state` — `GameState` is a
/// value type, which is what makes that safe.
@MainActor
@Observable
final class GameSession {
    /// The authoritative position.
    ///
    /// Settable because the scene still replaces it wholesale when a game is loaded, reset for a
    /// rematch, or rebuilt from an opponent's HexPgn. Phase 4 moves those three paths behind
    /// methods here; until then this is the seam, not a free-for-all — played moves go through
    /// `apply(_:)`.
    var state: GameState

    /// How the position stands for the side whose turn it is.
    ///
    /// Stored rather than computed: evaluating it means generating and testing every legal move
    /// for the side to move, so `apply(_:)` keeps the value it already had to compute instead of
    /// making readers pay for it again. Call `refreshStatus()` after replacing `state` wholesale.
    private(set) var status: GameStatus = .ongoing

    init(state: GameState = GameState()) {
        self.state = state
        refreshStatus()
    }

    /// Re-evaluates `status` against the current `state`. Needed after the scene replaces the
    /// position — a loaded save, a rematch, an opponent's move arriving over the network.
    func refreshStatus() {
        status = state.status()
    }

    // MARK: - Reading the position

    /// SAN-like notation for every half-move played so far, in order.
    var moveHistory: [String] {
        state.moveNotationHistory()
    }

    var currentPlayer: PieceColor {
        state.currentPlayer
    }

    /// Where the piece on `square` may legally move, or an empty list if it is empty or not the
    /// current player's.
    func legalMoves(at square: Square) -> [Square] {
        guard let piece = state[square] else { return [] }
        return MoveGenerator.validMoves(for: piece.color, type: piece.type, at: square, in: &state)
    }

    // MARK: - Playing a move

    /// Applies `move` to the position and reports what happened.
    ///
    /// Assumes the move is legal: the scene checks that against `legalMoves(at:)` before the piece
    /// is ever animated, and the CPU only ever returns moves its own generator produced.
    ///
    /// The order here is the order `finalizeMove` used, and it matters:
    ///
    /// 1. the capture is read before the destination is overwritten;
    /// 2. "is this the mover's first move" is read before the move is appended to HexPgn, which is
    ///    what that test counts;
    /// 3. derived state is refreshed *before* the side to move flips, because the repetition key
    ///    folds the new side to move into the freshly recomputed Zobrist hash;
    /// 4. the en passant flag is cleared for the side that is now to move, after the flip, since
    ///    their window to capture has passed;
    /// 5. the status is evaluated last, with the opponent to move, so "checkmate" means *they* are
    ///    mated.
    @discardableResult
    func apply(_ move: Move, promoteTo promotion: PieceType? = nil) -> [SessionEvent] {
        guard let moving = state[move.from] else { return [] }
        let mover = moving.color

        let wasCapture = state[move.to] != nil
        let wasPromotion = promotion != nil

        // HexPgn is a variant byte plus two bytes per move, so White is making its first move at
        // count 1 and Black at count 3.
        let wasMoversFirstMove = (mover == .white && state.HexPgn.count == 1)
            || (mover == .black && state.HexPgn.count == 3)

        let landedType = promotion ?? moving.type
        state[move.from] = nil
        state[move.to] = Piece(color: mover, type: landedType, hasMoved: true)

        state.addMoveToHexPgn(from: move.from, to: move.to,
                              promotionOffset: promotion?.hexPgnPromotionOffset ?? 0)
        state.visitedTileIndices.insert(move.to.boardIndex)

        if wasPromotion {
            state.recordPromotion(for: mover)
        }

        // En passant: a pawn moving diagonally onto an empty square takes the pawn that
        // double-stepped past it, which stands one row behind the destination.
        //
        // This used to happen in `GameScene.updateGameState` instead, *inside* an
        // `if let capturedPieceNode = findPieceNode(...)`, so clearing the board depended on
        // finding a sprite. `GameState.makeMove` — the path the CPU search sees — had always done
        // it here, in the engine. Now both do, and the scene removes the sprite for the square
        // this reports rather than working it out for itself.
        var enPassantCapture: Square?
        if landedType == .pawn && !wasCapture && move.from.col != move.to.col {
            let behind = move.to.offset(col: 0, row: mover == .white ? -1 : 1)
            if behind.isOnBoard && state[behind]?.isEnPassantTarget == true {
                state[behind] = nil
                enPassantCapture = behind
            }
        }

        if landedType == .king {
            if mover == .white {
                state.whiteKingPosition = move.to
            } else {
                state.blackKingPosition = move.to
            }
        }

        // A pawn's double step leaves it capturable en passant for exactly one opposing turn.
        var enPassantTarget: Square?
        if landedType == .pawn && abs(move.to.row - move.from.row) == 2 {
            state[move.to] = Piece(color: mover, type: landedType, hasMoved: true, isEnPassantTarget: true)
            state.enPassantSquare = move.to
            enPassantTarget = move.to
        }

        // The move above went through the board subscript, which maintains none of the state
        // derived from the board. Resync before anything reads it — check detection consults the
        // slider counts, the CPU evaluates on the material totals, and the repetition key below
        // needs the Zobrist hash.
        state.refreshDerivedState()

        let context = MoveContext(
            move: move,
            piece: state[move.to] ?? Piece(color: mover, type: landedType, hasMoved: true),
            wasCapture: wasCapture,
            wasPromotion: wasPromotion,
            wasMoversFirstMove: wasMoversFirstMove,
            enPassantTarget: enPassantTarget,
            enPassantCapture: enPassantCapture
        )

        state.currentPlayer = mover.opponent
        clearExpiredEnPassantTarget(for: state.currentPlayer)

        // After the side to move has flipped, so the recorded key describes whose turn it now is.
        state.recordPositionAfterMove(wasCapture: wasCapture, wasPawnMove: landedType == .pawn)

        var events: [SessionEvent] = [.moved(context)]

        refreshStatus()

        // currentPlayer is the opponent now, so a check here means *they* were just put in check.
        // Tallied per colour for The Great Hexcape.
        if case .check(let from) = status {
            state.recordPutInCheck(state.currentPlayer)
            events.append(.check(state.currentPlayer, from: from))
        }

        if let outcome = status.outcome(sideToMove: state.currentPlayer) {
            state.gameStatus = "ended"
            events.append(.ended(outcome))
        }

        return events
    }

    /// Clears the en passant flag once the window in which it could have been captured — the
    /// opponent's single next move — has passed.
    private func clearExpiredEnPassantTarget(for color: PieceColor) {
        guard let square = state.enPassantSquare, state[square]?.color == color else { return }
        state[square]?.isEnPassantTarget = false
        state.enPassantSquare = nil
    }
}
