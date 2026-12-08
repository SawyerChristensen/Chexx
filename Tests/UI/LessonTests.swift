import HexChessCore
import Testing
@testable import HexChessUI

/// The Learn tab's boards: a piece alone, the tiles it may go to lit (`LessonBoard`).
struct LessonTests {
    let board = Variant.glinski.board

    func name(_ cell: Cell) -> String { board.name(of: cell) }
    func cell(_ name: String) -> Cell { board.cell(named: name)! }

    /// Each starts in the middle, with as many tiles lit as the 1.x pictures had dots.
    @Test(arguments: [
        (PieceKind.ID.rook, 30), (.bishop, 12), (.queen, 42), (.king, 12), (.knight, 12),
    ])
    func eachPieceStartsInTheMiddle(kind: PieceKind.ID, tiles: Int) {
        let lesson = Lesson(kind, in: .glinski)
        #expect(lesson.men.map { name($0.cell) } == ["f6"])
        #expect(lesson.targets.count == tiles)
        #expect(Set(lesson.targets).count == tiles, "each tile once")
        #expect(!lesson.targets.contains(cell("f6")))
    }

    /// One pawn starts on the nearest tile to the middle that a pawn starts a game on, and may step
    /// one tile or two; the other a step from the end of its file, which it may only step onto.
    @Test func thePawnsBoardHasTwo() {
        let lesson = Lesson(.pawn, in: .glinski)
        #expect(lesson.men.map { name($0.cell) } == ["f5", "d8"])
        #expect(lesson.targets.map(name).sorted() == ["d9", "f6", "f7"])
        let promotions = lesson.moves(to: cell("d9"))
        #expect(promotions.map(\.from) == Array(repeating: cell("d8"), count: 4), "one step, never two")
        #expect(promotions.compactMap(\.promotion) == [.queen, .rook, .bishop, .knight])
    }

    @Test func aPieceGoesOnlyWhereItIsLit() {
        var lesson = Lesson(.rook, in: .glinski)
        let refused = lesson.play(Move(from: cell("f6"), to: cell("g7")))
        #expect(!refused, "a bishop's move")
        #expect(name(lesson.men[0].cell) == "f6")
        let moved = lesson.play(Move(from: cell("f6"), to: cell("f10")))
        #expect(moved)
        #expect(name(lesson.men[0].cell) == "f10")
        #expect(lesson.targets.contains(cell("f1")), "back down the file")
    }

    /// Promoted, a pawn is the piece chosen, and goes nowhere more: the other is all that is lit.
    @Test func aPromotedPawnStaysPut() {
        var lesson = Lesson(.pawn, in: .glinski)
        let unchosen = lesson.play(Move(from: cell("d8"), to: cell("d9")))
        #expect(!unchosen, "a pawn becomes something")
        let promoted = lesson.play(Move(from: cell("d8"), to: cell("d9"), promotion: .knight))
        #expect(promoted)
        #expect(lesson.men[1].piece == Piece(.white, .knight))
        #expect(lesson.men[1].isPromoted)
        #expect(lesson.targets.map(name).sorted() == ["f6", "f7"])
    }

    /// A star, not a dot, where a pawn picked up would be promoted: the end of its file once it is a
    /// step from it, and nowhere once it has been.
    @Test func theTilesAPawnIsPromotedOnAreStarred() {
        var lesson = Lesson(.pawn, in: .glinski)
        #expect(lesson.promotions(of: lesson.men[0]).isEmpty)
        #expect(lesson.promotions(of: lesson.men[1]).map(name) == ["d9"])
        var from = cell("f5")
        for step in ["f7", "f8", "f9", "f10"] {
            lesson.play(Move(from: from, to: cell(step)))
            from = cell(step)
        }
        #expect(lesson.promotions(of: lesson.men[0]).map(name) == ["f11"])
        lesson.play(Move(from: from, to: cell("f11"), promotion: .rook))
        lesson.play(Move(from: cell("d8"), to: cell("d9"), promotion: .bishop))
        #expect(lesson.men.allSatisfy { lesson.promotions(of: $0).isEmpty })
        let queen = Lesson(.queen, in: .glinski)
        #expect(queen.promotions(of: queen.men[0]).isEmpty)
    }

    /// Picked up, a piece has dots on its own tiles alone: each pawn's, not the other's.
    @Test func aPiecePickedUpHasDotsOnItsOwnTiles() {
        let lesson = Lesson(.pawn, in: .glinski)
        #expect(lesson.targets(of: lesson.men[0]).map(name).sorted() == ["f6", "f7"])
        #expect(lesson.targets(of: lesson.men[1]).map(name) == ["d9"], "four promotions, one tile")
    }

    /// The other pawn walks up its file and is promoted at the end of it, as any pawn is.
    @Test func thePawnUpTheMiddleIsPromotedToo() {
        var lesson = Lesson(.pawn, in: .glinski)
        var from = cell("f5")
        for step in ["f7", "f8", "f9", "f10"] {
            let moved = lesson.play(Move(from: from, to: cell(step)))
            #expect(moved)
            from = cell(step)
        }
        #expect(lesson.moves(to: cell("f11")).count == 4)
        let promoted = lesson.play(Move(from: from, to: cell("f11"), promotion: .queen))
        #expect(promoted)
        #expect(lesson.men[0].piece == Piece(.white, .queen))
        #expect(lesson.targets.map(name) == ["d9"])
    }
}
