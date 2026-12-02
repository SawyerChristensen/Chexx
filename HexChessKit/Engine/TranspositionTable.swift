import HexChessCore

/// Positions already searched, so reaching one another way costs nothing. A fixed size: 1.x's grew
/// for as long as a game lasted.
final class TranspositionTable {
    enum Bound: UInt8 {
        case none, exact, atLeast, atMost
    }

    struct Entry {
        var hash: UInt64 = 0
        var move = Move.none
        var score: Int16 = 0
        var depth: Int8 = 0
        /// Two bits of `Bound`, six of age.
        var flags: UInt8 = 0

        var bound: Bound { Bound(rawValue: flags & 3)! }
        var age: UInt8 { flags >> 2 }
    }

    private let entries: UnsafeMutablePointer<Entry>
    private let mask: UInt64
    private var age: UInt8 = 0

    /// - Parameter bits: the size is two to this power, at 16 bytes each. 19 bits is 8 MB.
    init(bits: Int = 19) {
        let count = 1 << bits
        mask = UInt64(count - 1)
        entries = .allocate(capacity: count)
        entries.initialize(repeating: Entry(), count: count)
    }

    deinit { entries.deallocate() }

    /// Entries from before are replaced first.
    func startNewSearch() { age = (age + 1) & 63 }

    @inline(__always)
    subscript(hash: UInt64) -> Entry? {
        let entry = entries[Int(hash & mask)]
        return entry.hash == hash && entry.bound != .none ? entry : nil
    }

    /// Mate scores count from this position rather than from the root, so they stay true when it
    /// is reached another way.
    func store(_ hash: UInt64, _ move: Move, score: Int, depth: Int, ply: Int, _ bound: Bound) {
        let slot = entries + Int(hash & mask)
        let old = slot.pointee
        if old.bound != .none, old.age == age, old.hash != hash, Int(old.depth) > depth { return }

        let kept = move == .none && old.hash == hash ? old.move : move
        slot.pointee = Entry(
            hash: hash, move: kept, score: Int16(clamping: Score.fromNode(score, ply: ply)),
            depth: Int8(clamping: depth), flags: bound.rawValue | age << 2)
    }
}

extension Move {
    /// Stands for "no move" where an optional would cost a byte.
    static let none = Move(from: Cell(raw: 0), to: Cell(raw: 0))
}
