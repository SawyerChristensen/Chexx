/// A position being played on in place. The CPU thinks on one of these, and `Position` uses one
/// for every question it is asked, so there is a single implementation of the rules.
///
/// Not `Sendable`: one thread owns it.
package final class Board {
    package let rules: Rules
    /// A piece code for each cell.
    package let cells: UnsafeMutablePointer<UInt8>
    /// Zero for White.
    package var side: Int
    package var quietPlies: Int
    /// Describes the pieces, the side to move and any en passant right. Not `quietPlies`.
    package var hash: UInt64
    var enPassant: EnPassant
    private let royals: UnsafeMutablePointer<UInt8>

    /// A pawn that just pushed more than one tile, if an enemy pawn attacks a tile it passed over.
    struct EnPassant: Hashable, Sendable {
        var pawn = noCell
        var passed = noCell
        var passedFirst = noCell

        static let none = EnPassant()

        @inline(__always)
        func passes(_ cell: UInt8) -> Bool {
            pawn != noCell && (passed == cell || passedFirst == cell)
        }
    }

    /// What `unmake` needs to restore the position exactly.
    package struct Undo {
        package let move: Move
        /// The piece that moved, as it was before any promotion.
        package let moved: UInt8
        /// The piece taken, or zero.
        package let captured: UInt8
        let capturedOn: UInt8
        let enPassant: EnPassant
        let quietPlies: Int
        let hash: UInt64
    }

    init(rules: Rules, cells codes: [UInt8], side: Side, enPassant: EnPassant, quietPlies: Int, hash: UInt64) {
        self.rules = rules
        self.side = Int(side.rawValue)
        self.enPassant = enPassant
        self.quietPlies = quietPlies
        self.hash = hash
        cells = .allocate(capacity: codes.count)
        cells.initialize(from: codes, count: codes.count)
        royals = .allocate(capacity: 2)
        royals.initialize(repeating: noCell, count: 2)
        for (cell, code) in codes.enumerated() where rules.isRoyal[Int(code)] {
            royals[code.codeSide] = UInt8(cell)
        }
    }

    deinit {
        cells.deallocate()
        royals.deallocate()
    }

    @inline(__always)
    package func royalCell(of side: Int) -> UInt8 { royals[side] }

    // MARK: - Making moves

    /// Plays a move the piece on `move.from` can make, whether or not it leaves its king in check.
    @discardableResult
    package func make(_ move: Move) -> Undo {
        let from = move.from.raw
        let to = move.to.raw
        let moved = cells[Int(from)]
        var captured = cells[Int(to)]
        var capturedOn = to
        let isPawn = rules.isPawn[Int(moved)]

        if isPawn, captured == 0, enPassant.passes(to),
           rules.pawnCaptures[rules.row(moved, from)].contains(to) {
            capturedOn = enPassant.pawn
            captured = cells[Int(capturedOn)]
        }

        let undo = Undo(
            move: move, moved: moved, captured: captured, capturedOn: capturedOn,
            enPassant: enPassant, quietPlies: quietPlies, hash: hash)

        let landed = move.promotion.map { $0.rawValue | (moved & 0x10) } ?? moved
        if captured != 0 {
            cells[Int(capturedOn)] = 0
            hash ^= rules.key(captured, capturedOn)
        }
        cells[Int(from)] = 0
        cells[Int(to)] = landed
        hash ^= rules.key(moved, from) ^ rules.key(landed, to)
        if rules.isRoyal[Int(moved)] { royals[side] = to }

        if enPassant.pawn != noCell {
            hash ^= rules.enPassantKey(enPassant.pawn)
            enPassant = .none
        }
        if isPawn, captured == 0, rules.allowsEnPassant[Int(moved)] {
            offerEnPassant(moved, from, to)
        }

        quietPlies = isPawn || captured != 0 ? 0 : quietPlies + 1
        side ^= 1
        hash ^= rules.blackToMoveKey
        return undo
    }

    package func unmake(_ undo: Undo) {
        let from = Int(undo.move.from.raw)
        let to = Int(undo.move.to.raw)
        side ^= 1
        cells[to] = 0
        cells[from] = undo.moved
        if undo.captured != 0 { cells[Int(undo.capturedOn)] = undo.captured }
        if rules.isRoyal[Int(undo.moved)] { royals[side] = UInt8(from) }
        enPassant = undo.enPassant
        quietPlies = undo.quietPlies
        hash = undo.hash
    }

    /// Passes the turn. Only the search does this, to ask how bad doing nothing would be.
    package func makeNull() -> Undo {
        let nowhere = Move(from: Cell(raw: 0), to: Cell(raw: 0))
        let undo = Undo(
            move: nowhere, moved: 0, captured: 0, capturedOn: 0,
            enPassant: enPassant, quietPlies: quietPlies, hash: hash)
        if enPassant.pawn != noCell {
            hash ^= rules.enPassantKey(enPassant.pawn)
            enPassant = .none
        }
        quietPlies += 1
        side ^= 1
        hash ^= rules.blackToMoveKey
        return undo
    }

    package func unmakeNull(_ undo: Undo) {
        side ^= 1
        enPassant = undo.enPassant
        quietPlies = undo.quietPlies
        hash = undo.hash
    }

    // MARK: - En passant

    /// Notes a long push, but only if it could be captured. Otherwise two identical positions
    /// would count as different and a repeated position would be missed.
    private func offerEnPassant(_ pawn: UInt8, _ from: UInt8, _ to: UInt8) {
        let firstRow = rules.row(pawn, from) * rules.pathsPerPawn
        for path in 0..<rules.pathsPerPawn {
            let tiles = rules.pawnPaths[firstRow + path]
            guard let steps = tiles.firstIndex(of: to), steps > 0 else { continue }
            let first = tiles[0]
            let last = tiles[steps - 1]
            if isAttacked(first, byPawnsOf: side ^ 1)
                || (last != first && isAttacked(last, byPawnsOf: side ^ 1)) {
                setEnPassant(EnPassant(pawn: to, passed: last, passedFirst: first))
            }
            return
        }
    }

    func setEnPassant(_ right: EnPassant) {
        if enPassant.pawn != noCell { hash ^= rules.enPassantKey(enPassant.pawn) }
        enPassant = right
        if right.pawn != noCell { hash ^= rules.enPassantKey(right.pawn) }
    }

    private func isAttacked(_ cell: UInt8, byPawnsOf side: Int) -> Bool {
        for code in rules.steppers[side] where rules.allowsEnPassant[Int(code)] {
            for from in rules.stepsTo[rules.row(code, cell)] where cells[Int(from)] == code {
                return true
            }
        }
        return false
    }
}
