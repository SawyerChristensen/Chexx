import HexChessCore
import HexChessTestSupport
import Testing

/// Counts of every way to play the opening. 51 is Gliński's published figure; the rest were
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
}

private let isRelease: Bool = {
    var release = true
    assert({ release = false; return true }())
    return release
}()
