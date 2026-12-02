/// Moves waiting to be tried, each with a score to sort by. A search pushes the moves of each
/// position on top of the last one's and cuts them off again when it is done, so it never allocates.
package final class MoveStack {
    /// Behind a pointer for speed, as in `Board`.
    private let state: UnsafeMutablePointer<State>

    private struct State {
        var moves: UnsafeMutablePointer<Move>
        var scores: UnsafeMutablePointer<Int32>
        var capacity: Int
        var count = 0
    }

    package init() {
        state = .allocate(capacity: 1)
        state.initialize(to: State(
            moves: .allocate(capacity: 1024), scores: .allocate(capacity: 1024), capacity: 1024))
        state.pointee.scores.initialize(repeating: 0, count: 1024)
    }

    deinit {
        state.pointee.moves.deallocate()
        state.pointee.scores.deallocate()
        state.deallocate()
    }

    package var count: Int { state.pointee.count }

    @inline(__always)
    package subscript(index: Int) -> Move {
        assert(index < count)
        return state.pointee.moves[index]
    }

    package func setScore(_ score: Int, at index: Int) {
        assert(index < count)
        state.pointee.scores[index] = Int32(truncatingIfNeeded: score)
    }

    @inline(__always)
    package func append(_ move: Move) {
        if state.pointee.count == state.pointee.capacity { grow() }
        (state.pointee.moves + state.pointee.count).initialize(to: move)
        state.pointee.count += 1
    }

    @inline(__always)
    func append(_ from: UInt8, _ to: UInt8) {
        append(Move(from: Cell(raw: from), to: Cell(raw: to)))
    }

    package func cut(to newCount: Int) { state.pointee.count = newCount }

    /// Brings the highest-scored move from `index` onwards to `index` and gives it back. Usually
    /// only a few moves of a position are tried, so this beats sorting them all.
    package func takeBest(at index: Int) -> Move {
        let count = state.pointee.count
        assert(index < count)
        let moves = state.pointee.moves
        let scores = state.pointee.scores
        var best = index
        var other = index + 1
        while other < count {
            if scores[other] > scores[best] { best = other }
            other += 1
        }
        if best != index {
            (moves[best], moves[index]) = (moves[index], moves[best])
            (scores[best], scores[index]) = (scores[index], scores[best])
        }
        return moves[index]
    }

    private func grow() {
        let capacity = state.pointee.capacity
        state.pointee.moves = Self.copy(state.pointee.moves, count: capacity)
        state.pointee.scores = Self.copy(state.pointee.scores, count: capacity)
        (state.pointee.scores + capacity).initialize(repeating: 0, count: capacity)
        state.pointee.capacity = capacity * 2
    }

    private static func copy<Element>(
        _ old: UnsafeMutablePointer<Element>, count: Int
    ) -> UnsafeMutablePointer<Element> {
        let new = UnsafeMutablePointer<Element>.allocate(capacity: count * 2)
        new.moveInitialize(from: old, count: count)
        old.deallocate()
        return new
    }
}
