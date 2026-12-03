import HexChessCore
import HexChessTestSupport
import Testing

/// Counts of every way to play the opening. 51 is Gliński's published figure; the rest of his were
/// measured three ways that agree: two generators, and 1.x with its en passant bug fixed.
@Suite struct PerftTests {
    @Test(arguments: [(1, 51), (2, 2_586), (3, 137_858)])
    func glinski(depth: Int, count: Int) {
        #expect(Position(.glinski).perft(depth) == count)
    }

    /// About half a second in release and half a minute in debug: `swift test -c release`.
    @Test(.enabled(if: isRelease)) func glinskiDepth4() {
        #expect(Position(.glinski).perft(4) == 7_282_418)
    }

    /// No counts for McCooey's game are published. These were measured two ways that agree: this
    /// generator, and a separate one written from the rules alone for the purpose, sharing no code
    /// with it, which also gives every Gliński figure above, depth 4 included. Depth 1 was counted
    /// by hand too: 13 pawn moves (the f-pawn pushes one), 5 for each knight and 8 for the bishop
    /// on f3; nothing else can move.
    @Test(arguments: [(1, 31), (2, 947), (3, 33_307)])
    func mccooey(depth: Int, count: Int) {
        #expect(Position(.mccooey).perft(depth) == count)
    }

    @Test(.enabled(if: isRelease)) func mccooeyDepth4() {
        #expect(Position(.mccooey).perft(4) == 1_157_852)
    }
}

private let isRelease: Bool = {
    var release = true
    assert({ release = false; return true }())
    return release
}()
