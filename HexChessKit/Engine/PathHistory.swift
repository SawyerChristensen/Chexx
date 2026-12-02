/// The hashes of the positions before this one, from the start of the game to the end of the line
/// being searched.
final class PathHistory {
    /// Behind a pointer for speed, as in `Board`.
    private let state: UnsafeMutablePointer<State>

    private struct State {
        var hashes: UnsafeMutablePointer<UInt64>
        var capacity: Int
        var count = 0
    }

    init() {
        state = .allocate(capacity: 1)
        state.initialize(to: State(hashes: .allocate(capacity: 1024), capacity: 1024))
    }

    deinit {
        state.pointee.hashes.deallocate()
        state.deallocate()
    }

    func start(with game: some Collection<UInt64>) {
        state.pointee.count = 0
        for hash in game { append(hash) }
    }

    func append(_ hash: UInt64) {
        if state.pointee.count == state.pointee.capacity { grow() }
        state.pointee.hashes[state.pointee.count] = hash
        state.pointee.count += 1
    }

    func removeLast() { state.pointee.count -= 1 }

    /// Whether a position with this hash and the same side to move occurred in the last few moves.
    func contains(_ hash: UInt64, within plies: Int) -> Bool {
        let count = state.pointee.count
        let oldest = max(0, count - plies)
        var index = count - 4
        while index >= oldest {
            if state.pointee.hashes[index] == hash { return true }
            index -= 2
        }
        return false
    }

    private func grow() {
        let larger = UnsafeMutablePointer<UInt64>.allocate(capacity: state.pointee.capacity * 2)
        larger.moveInitialize(from: state.pointee.hashes, count: state.pointee.count)
        state.pointee.hashes.deallocate()
        state.pointee.hashes = larger
        state.pointee.capacity *= 2
    }
}
