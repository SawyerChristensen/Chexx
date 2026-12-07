import HexChessCore
import HexChessUI
import XCTest
@testable import HexChess

/// What the player bars show under the names: the pieces each side took, and who is ahead.
@MainActor
final class GameMaterialTests: XCTestCase {
    /// The mate in nine: 6. Bxk7 takes a pawn, 7. Bxh8+ a rook and 7... Bxh8 the bishop back,
    /// then 8. Nxg6 and 9. Nxi7# a pawn each.
    private func material(after plies: Int) throws -> GameMaterial {
        GameMaterial(try Game(.glinski, trusting: Array(TestGames.whiteMatesInNine.prefix(plies))))
    }

    func testNothingIsTakenAndNobodyIsAheadBeforeTheFirstCapture() throws {
        let material = try material(after: 10)

        XCTAssertTrue(material.taken(by: .white).isEmpty)
        XCTAssertTrue(material.taken(by: .black).isEmpty)
        XCTAssertNil(material.lead(of: .white))
        XCTAssertNil(material.lead(of: .black))
    }

    func testWhatASideTookIsListedTheLeastValuableFirstAndItsLeadIsCounted() throws {
        let material = try material(after: 13)

        XCTAssertEqual(material.taken(by: .white), [Piece(.black, .pawn), Piece(.black, .rook)])
        XCTAssertTrue(material.taken(by: .black).isEmpty)
        XCTAssertEqual(material.lead(of: .white), 6)
        XCTAssertNil(material.lead(of: .black), "only the side ahead has a lead")
    }

    func testBothSidesTakingsCountAgainstEachOther() throws {
        let material = try material(after: 17)

        XCTAssertEqual(
            material.taken(by: .white),
            [Piece(.black, .pawn), Piece(.black, .pawn), Piece(.black, .pawn), Piece(.black, .rook)])
        XCTAssertEqual(material.taken(by: .black), [Piece(.white, .bishop)])
        XCTAssertEqual(material.lead(of: .white), 5)
    }
}
