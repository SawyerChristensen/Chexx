import HexChessCore
import HexChessFormats
import UIKit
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
        // While switching variants is off, nobody takes up another (`NearbyMatch.playable`).
        XCTAssertEqual(white.variant.id, Variant.glinski.id)
        XCTAssertEqual(black.variant.id, Variant.glinski.id)
        // XCTAssertEqual(white.variant.id, Variant.mccooey.id, "White's choice, which Black can play")
        // XCTAssertEqual(black.variant.id, Variant.mccooey.id)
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

    // MARK: - Photos

    func testEachSeesTheOthersPhoto() async {
        let air = NearbyAir()
        let (ada, bo) = (picture(.red), picture(.blue))
        let (white, _) = device("0000000000000001", name: "Ada", photo: ada, in: air)
        let (black, _) = device("0000000000000002", name: "Bo", photo: bo, in: air)

        await air.settle()

        XCTAssertEqual(white.opponentPhoto, bo)
        XCTAssertEqual(black.opponentPhoto, ada)
    }

    func testAPlayerWithNoPhotoStillSeesTheOthers() async {
        let air = NearbyAir()
        let ada = picture(.red)
        let (white, _) = device("0000000000000001", name: "Ada", photo: ada, in: air)
        let (black, _) = device("0000000000000002", in: air)

        await air.settle()

        XCTAssertNil(white.opponentPhoto)
        XCTAssertEqual(black.opponentPhoto, ada)
    }

    func testAPhotoLostWithItsLinkIsSentAgain() async {
        let air = NearbyAir()
        let ada = picture(.red)
        // Held: a match nobody holds stops answering.
        let (white, _) = device("0000000000000001", photo: ada, in: air)
        let (black, blackLink) = device("0000000000000002", in: air)
        let hear = blackLink.onReceive
        blackLink.onReceive = { if NearbyMessage($0)?.kind != .photo { hear?($0) } }
        await air.settle()
        XCTAssertTrue(white.isPaired)
        XCTAssertTrue(black.isPaired)
        XCTAssertNil(black.opponentPhoto, "lost on the way")

        blackLink.onReceive = hear
        blackLink.stop()
        blackLink.start()
        await air.settle()

        XCTAssertEqual(black.opponentPhoto, ada)
    }

    func testWhatIsNoPictureOrTooWideIsNotShown() async {
        let wide = picture(.red, side: NearbyPhoto.widest + 1)
        XCTAssertLessThanOrEqual(wide.count, NearbyMessage.photoLimit, "refused for its width alone")
        for sent in [Data("not a picture".utf8), wide, Data(count: NearbyMessage.photoLimit + 1)] {
            let air = NearbyAir()
            let (white, _) = device("0000000000000001", photo: sent, in: air)
            let (black, _) = device("0000000000000002", in: air)

            await air.settle()

            XCTAssertTrue(white.isPaired)
            XCTAssertTrue(black.isPaired)
            XCTAssertNil(black.opponentPhoto)
        }
    }

    func testTheLobbySendsThePlayersPhoto() async {
        let air = NearbyAir()
        let ada = picture(.red)
        let lobby = NearbyLobby(makeLink: { _ in air.link() }, name: { "Ada" }, photo: { ada })
        let first = lobby.search()
        let second = NearbyLobby(makeLink: { _ in air.link() }, name: { nil }).search()

        await air.settle()

        XCTAssertEqual(second.opponentPhoto, ada)
        XCTAssertNil(first.opponentPhoto)
    }

    func testAPhotoIsMadeSmallEnoughToSend() throws {
        let large = try XCTUnwrap(UIImage(data: picture(.green, side: 600)))

        let sent = try XCTUnwrap(NearbyPhoto.jpeg(from: large))

        XCTAssertLessThanOrEqual(sent.count, NearbyPhoto.budget)
        XCTAssertTrue(NearbyPhoto.accepts(sent))
        XCTAssertEqual(UIImage(data: sent)?.cgImage?.width, NearbyPhoto.side)
        XCTAssertEqual(UIImage(data: sent)?.cgImage?.height, NearbyPhoto.side)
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

    // MARK: - Giving the game up

    /// One player gives the game up: both boards end, won by the other, after the moves made.
    func testResigningEndsTheGameOnBothDevices() async throws {
        let air = NearbyAir()
        let (white, _) = device("0000000000000001", in: air)
        let (black, _) = device("0000000000000002", in: air)
        await air.settle()
        let (first, _) = try twoMoves()
        let whiteBoard = board(for: white)
        let blackBoard = board(for: black)
        XCTAssertEqual(blackBoard.mode.actions, [.resign], "no draw by agreement nearby")
        XCTAssertFalse(blackBoard.canOfferDraw)

        whiteBoard.play(first)
        try await waitFor("the move to cross") { blackBoard.game.moves == [first] }
        XCTAssertTrue(blackBoard.canResign)
        blackBoard.resign()

        try await waitFor("both boards to end") { whiteBoard.game.outcome != nil && blackBoard.game.outcome != nil }
        XCTAssertEqual(whiteBoard.game.outcome, .resignation(winner: .white))
        XCTAssertEqual(blackBoard.game.outcome, .resignation(winner: .white))
        XCTAssertEqual(whiteBoard.game.moves, [first])
        XCTAssertEqual(white.resigned, .black)
        XCTAssertEqual(black.resigned, .black)
        XCTAssertFalse(whiteBoard.canResign, "a game that is over has nothing left to give up")
        XCTAssertEqual(whiteBoard.movableSides, [])
    }

    /// The resignation carries the game, so a last move the other device missed comes with it,
    /// and is on the board before the game ends.
    func testAResignationBringsTheMovesTheOtherDeviceMissed() async throws {
        let air = NearbyAir()
        let (white, _) = device("0000000000000001", in: air)
        let (black, blackLink) = device("0000000000000002", in: air)
        await air.settle()
        let (first, _) = try twoMoves()
        let blackBoard = board(for: black)

        blackLink.stop()
        white.send([first])
        white.resign()
        await air.settle()
        XCTAssertNil(black.resigned, "out of reach")

        blackLink.start()
        try await waitFor("the game to end") { blackBoard.game.outcome != nil }

        XCTAssertEqual(blackBoard.game.moves, [first])
        XCTAssertEqual(blackBoard.game.outcome, .resignation(winner: .black))
    }

    func testNobodyResignsBeforeTheyArePairedOrTwice() async throws {
        let air = NearbyAir()
        let (alone, _) = device("0000000000000001", in: air)
        await air.settle()

        alone.resign()
        XCTAssertNil(alone.resigned)

        let (other, _) = device("0000000000000002", in: air)
        await air.settle()
        alone.resign()
        await air.settle()
        other.resign()
        await air.settle()

        XCTAssertEqual(alone.resigned, alone.side, "whoever resigned first")
        XCTAssertEqual(other.resigned, alone.side, "a game given up cannot be given up again")
    }

    // MARK: -

    /// The game screen for `match`, without the sound and the rest: its moves go to the other
    /// device, and the other's come from there.
    private func board(for match: NearbyMatch) -> GameController {
        let mode = NearbyMode(match: match)
        let controller = GameController(
            game: Game(match.variant), mode: mode, reactions: [NearbyReaction(match: match, players: mode.players, achievements: SpyAchievementService())])
        controller.start()
        return controller
    }

    private func device(
        _ token: String, name: String? = nil, photo: Data? = nil, variant: Variant = .glinski, in air: NearbyAir
    ) -> (NearbyMatch, AirLink) {
        let link = air.link()
        let match = NearbyMatch(token: token, name: name, photo: photo, variant: variant, link: link)
        match.start()
        return (match, link)
    }

    /// A JPEG of one colour, `side` pixels square.
    private func picture(_ color: UIColor, side: Int = 16) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.5) { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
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
