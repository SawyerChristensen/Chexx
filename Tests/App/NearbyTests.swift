import Foundation
import HexChessCore
import XCTest
@testable import HexChess

/// Finding someone nearby and playing them, in a room in memory (`NearbyAir`) where Bluetooth
/// would be: who pairs with whom, the sides and variant they agree on, the moves between them, and
/// what happens when a link drops or someone leaves.
@MainActor
final class NearbyTests: XCTestCase {

    // MARK: - Pairing

    func testTwoDevicesPairOnOppositeSidesInTheVariantWhiteChose() async {
        let air = NearbyAir()
        let (white, _) = device("0000000000000001", name: "Ada", variant: .mccooey, in: air)
        let (black, _) = device("0000000000000002", name: nil, variant: .glinski, in: air)

        await air.settle()

        XCTAssertTrue(white.isPaired)
        XCTAssertTrue(black.isPaired)
        XCTAssertEqual(white.side, .white, "the lower token plays White")
        XCTAssertEqual(black.side, .black)
        XCTAssertEqual(white.variant.id, Variant.mccooey.id, "White's choice, which Black can play")
        XCTAssertEqual(black.variant.id, Variant.mccooey.id)
        XCTAssertEqual(black.opponentName, "Ada")
        XCTAssertNil(white.opponentName, "Black goes by no name")
    }

    func testALoneDeviceKeepsLooking() async {
        let air = NearbyAir()
        let (alone, _) = device("0000000000000001", in: air)

        await air.settle()

        XCTAssertFalse(alone.isPaired)
    }

    /// Three at once: two pair, and the third, chosen by nobody, goes on looking rather than
    /// breaking up the pair.
    func testAThirdDeviceDoesNotBreakAPair() async {
        let air = NearbyAir()
        let (a, _) = device("0000000000000001", in: air)
        let (b, _) = device("0000000000000002", in: air)
        let (c, _) = device("0000000000000003", in: air)

        await air.settle()

        XCTAssertEqual([a, b, c].filter(\.isPaired).count, 2, "exactly one pair")
        let pair = [a, b, c].filter(\.isPaired)
        XCTAssertNotEqual(pair[0].side, pair[1].side)
    }

    /// Someone who stops looking before anyone pairs with them is forgotten.
    func testADeviceThatLeavesBeforePairingIsForgotten() async {
        let air = NearbyAir()
        let (gone, _) = device("0000000000000001", in: air)
        gone.leave()
        await air.settle()
        let (a, _) = device("0000000000000002", in: air)
        let (b, _) = device("0000000000000003", in: air)

        await air.settle()

        XCTAssertTrue(a.isPaired)
        XCTAssertTrue(b.isPaired)
        XCTAssertEqual(a.side, .white)
    }

    // MARK: - Playing

    func testMovesCrossBetweenThePair() async throws {
        let air = NearbyAir()
        let (white, _) = device("0000000000000001", in: air)
        let (black, _) = device("0000000000000002", in: air)
        await air.settle()
        let (first, second) = try twoMoves()

        white.send([first])
        let heardByBlack = await black.move(after: [])
        black.send([first, second])
        let heardByWhite = await white.move(after: [first])

        XCTAssertEqual(heardByBlack, first)
        XCTAssertEqual(heardByWhite, second)
    }

    /// A move sent while the other device was out of reach reaches it when it is back.
    func testADeviceBackInReachCatchesUp() async throws {
        let air = NearbyAir()
        let (white, _) = device("0000000000000001", in: air)
        let (black, blackLink) = device("0000000000000002", in: air)
        await air.settle()
        let (first, _) = try twoMoves()

        blackLink.stop()
        white.send([first])
        await air.settle()
        XCTAssertEqual(black.moves, [], "out of reach")

        blackLink.start()
        await air.settle()

        XCTAssertEqual(black.moves, [first])
    }

    func testLeavingTellsTheOpponent() async {
        let air = NearbyAir()
        let (white, _) = device("0000000000000001", in: air)
        let (black, _) = device("0000000000000002", in: air)
        await air.settle()

        white.leave()
        await air.settle()

        XCTAssertTrue(black.opponentLeft)
        XCTAssertFalse(white.opponentLeft)
    }

    func testWaitingForAMoveEndsWhenThisDeviceLeaves() async {
        let air = NearbyAir()
        let (white, _) = device("0000000000000001", in: air)
        _ = device("0000000000000002", in: air)
        await air.settle()

        async let waiting = white.move(after: [])
        await Task.yield()
        white.leave()

        let move = await waiting
        XCTAssertNil(move)
    }

    // MARK: -

    private func device(
        _ token: String, name: String? = nil, variant: Variant = .glinski, in air: NearbyAir
    ) -> (NearbyMatch, AirLink) {
        let link = air.link()
        let match = NearbyMatch(token: token, name: name, variant: variant, link: link)
        match.start()
        return (match, link)
    }

    /// White's first legal move in Gliński's, and Black's first legal reply.
    private func twoMoves() throws -> (Move, Move) {
        let start = Game(.glinski)
        let first = try XCTUnwrap(start.position.legalMoves().first)
        let next = try start.playing(first).game
        let second = try XCTUnwrap(next.position.legalMoves().first)
        return (first, second)
    }
}
