import Foundation
import HexChessCore
import HexChessUI
import XCTest
@testable import HexChess

/// Giving an online game up, and agreeing a draw, between two devices on the in-memory server,
/// which settles both as the Hex Chess server does (`Backend/cloudflare/src/games/match.ts`): the
/// game ends for both players when the server says so, and not before. And looking back through
/// one, which changes nothing in it.
@MainActor
final class OnlineEndingTests: XCTestCase {
    /// Two devices at one game: Ana made it and plays Black, Sam joined it and plays White.
    @MainActor
    private struct Table {
        let server: InMemoryServer
        let maker: OnlineDevice
        let joiner: OnlineDevice
        let made: OnlineMatch
        let joined: OnlineMatch
        let black: GameController
        let white: GameController

        var code: String { made.code }
        var game: OnlineGame? { server.games[made.code] }
    }

    private func table(makerElo: Int = Elo.start, guestJoins: Bool = false) async throws -> Table {
        let server = InMemoryServer()
        server.putPlayer("maker", name: "Ana", elo: makerElo)
        server.putPlayer("joiner", name: "Sam", elo: guestJoins ? nil : Elo.start)
        let maker = OnlineDevice("maker", on: server)
        let joiner = OnlineDevice("joiner", on: server, isGuest: guestJoins)
        let made = try await maker.lobby.create()
        let black = maker.play(made)
        let joined = try await joiner.lobby.join(made.code)
        let white = joiner.play(joined)
        try await waitFor("the maker to see someone join") { made.isBeingPlayed && made.opponent != nil }
        return Table(server: server, maker: maker, joiner: joiner, made: made, joined: joined, black: black, white: white)
    }

    /// Plays `moves` on the two boards, each waiting for the other to see it.
    private func play(_ moves: [Move], at table: Table) async throws {
        for move in moves {
            let ply = table.white.game.moves.count
            let (mover, other) = ply.isMultiple(of: 2) ? (table.white, table.black) : (table.black, table.white)
            mover.play(move)
            XCTAssertEqual(mover.game.moves.count, ply + 1)
            try await waitFor("move \(ply + 1) to reach the other device") { other.game.moves.count == ply + 1 }
        }
    }

    private var opening: [Move] { Array(TestGames.whiteMatesInNine.prefix(3)) }

    // MARK: - Looking back

    /// Stepping back through an online game only looks, as on chess.com: the board takes no move
    /// until it is back at the newest, nothing reaches the server, and the opponent's next move
    /// brings the board back to the game as it stands.
    func testLookingBackOnlineTakesNoMoveAndTheNextMoveBringsTheBoardBack() async throws {
        let table = try await table()
        try await play(opening, at: table)
        let reply = TestGames.whiteMatesInNine[3]
        XCTAssertEqual(table.black.movableSides, [.black])

        table.black.step(by: -1)
        XCTAssertEqual(table.black.shownPly, 2)
        XCTAssertEqual(table.black.movableSides, [], "an earlier move is only looked at")
        table.black.play(reply)
        XCTAssertEqual(table.black.game.moves, opening, "a move that is legal as the game stands is still refused")
        XCTAssertEqual(table.black.shownPly, 2)
        XCTAssertEqual(table.game?.moves, opening, "and the server never hears of it")

        // White looks back too, while waiting. Black's move, made at the newest, arrives.
        table.white.show(ply: 0)
        XCTAssertEqual(table.white.movableSides, [])
        table.black.show(ply: 99)
        XCTAssertEqual(table.black.movableSides, [.black])
        table.black.play(reply)
        try await waitFor("Black's move to reach White") { table.white.game.moves.count == 4 }
        XCTAssertEqual(table.white.shownPly, 4, "the board shows the game as it stands")
        XCTAssertEqual(table.white.movableSides, [.white])
    }

    // MARK: - Resigning

    func testResigningEndsTheGameForBothAndTheServerRatesItALoss() async throws {
        let table = try await table()
        try await play(opening, at: table)
        XCTAssertEqual(table.black.mode.actions, [.resign, .offerDraw])
        XCTAssertTrue(table.black.canResign)

        table.black.resign()

        XCTAssertNil(table.black.game.outcome, "not over until the server says so")
        XCTAssertFalse(table.black.canResign, "once is enough")
        try await waitFor("both boards to end") { table.black.game.outcome != nil && table.white.game.outcome != nil }
        XCTAssertEqual(table.black.game.outcome, .resignation(winner: .white))
        XCTAssertEqual(table.white.game.outcome, .resignation(winner: .white))
        XCTAssertEqual(table.white.game.moves, opening, "the board is as it was left")
        XCTAssertEqual(table.game?.end, OnlineGame.End(kind: "resignation", winner: .white, ply: 3))
        XCTAssertEqual(table.game?.rated, true)

        try await waitFor("both ratings") { table.joined.rating != .unknown && table.made.rating != .unknown }
        XCTAssertEqual(table.joined.rating, .changed(from: 1000, to: 1016))
        XCTAssertEqual(table.made.rating, .changed(from: 1000, to: 984))
        XCTAssertEqual(table.server.players["joiner"]?.elo, 1016)
        XCTAssertEqual(table.server.players["maker"]?.elo, 984)

        // The server said it; neither app reports it back, so nothing is there to dispute.
        XCTAssertNil(table.server.reports[table.code])
        XCTAssertNil(table.maker.lastGame.code)
        XCTAssertNil(table.joiner.lastGame.code)
        XCTAssertEqual(table.white.movableSides, [])
        XCTAssertFalse(table.white.canResign || table.white.canOfferDraw)
        XCTAssertEqual(table.maker.liveActivity.finished.map(\.headline), ["You lost"])
        XCTAssertEqual(table.maker.liveActivity.finished.first?.endingLine, "Resignation")
        XCTAssertEqual(table.joiner.liveActivity.finished.map(\.headline), ["You won!"])
    }

    /// Whoever is to move may resign, and a game against a guest still counts for neither.
    func testEitherPlayerMayResignOnEitherTurn() async throws {
        let table = try await table(guestJoins: true)
        XCTAssertEqual(table.white.game.sideToMove, .white)

        table.white.resign()

        try await waitFor("both boards to end") { table.black.game.outcome != nil && table.white.game.outcome != nil }
        XCTAssertEqual(table.black.game.outcome, .resignation(winner: .black))
        XCTAssertEqual(table.game?.end, OnlineGame.End(kind: "resignation", winner: .black, ply: 0))
        XCTAssertEqual(table.game?.rated, false)
        try await waitFor("the guest to be told") { table.joined.rating == .guest }
        XCTAssertEqual(table.server.players["maker"]?.elo, Elo.start)
    }

    func testAGameNobodyHasJoinedCannotBeResigned() async throws {
        let server = InMemoryServer()
        let maker = OnlineDevice("maker", on: server)
        let made = try await maker.lobby.create()
        let black = maker.play(made)

        XCTAssertFalse(black.canResign)
        XCTAssertFalse(black.canOfferDraw)
        black.resign()
        made.resign()
        try await Task.sleep(for: .milliseconds(30))

        XCTAssertEqual(server.games[made.code]?.status, .waiting)
        XCTAssertNil(black.game.outcome)
        XCTAssertThrowsError(try server.resign(made.code, by: "maker")) {
            XCTAssertEqual($0 as? InMemoryServer.Refused, .reason("notPlaying"))
        }
    }

    /// The winner's device was away: the game it comes back to is over, and says so once.
    func testAGameResignedWhileItsOpponentWasAwayEndsWhenTheyComeBackAndOnlyThen() async throws {
        let table = try await table()
        try await play(opening, at: table)
        table.white.stop()
        XCTAssertEqual(table.joiner.lastGame.code, table.code, "left in the middle, to come back to")

        try table.server.resign(table.code, by: "maker")
        let back = try await table.joiner.lobby.resume()
        XCTAssertNil(back.startingEnd, "this device has not shown the end yet")
        let white = table.joiner.play(back)

        XCTAssertNil(white.game.outcome)
        try await waitFor("the game to end on coming back") { white.game.outcome != nil }
        XCTAssertEqual(white.game.outcome, .resignation(winner: .white))
        XCTAssertEqual(table.joiner.liveActivity.finished.count, 1)
        XCTAssertNil(table.joiner.lastGame.code)

        // Its code typed in again shows the finished game, and tells nobody anything twice.
        let again = try await table.joiner.lobby.join(table.code)
        XCTAssertEqual(again.startingEnd, .resignation(winner: .white))
        let shown = table.joiner.play(again)
        XCTAssertEqual(shown.game.outcome, .resignation(winner: .white), "over from the start")
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(table.joiner.liveActivity.finished.count, 1)
    }

    // MARK: - Agreeing a draw

    func testADrawOfferedAndAcceptedEndsTheGameAHalfEach() async throws {
        let table = try await table(makerElo: 1200)
        try await play(opening, at: table)
        XCTAssertTrue(table.white.canOfferDraw)

        table.white.offerDraw()

        XCTAssertEqual(table.white.drawOffer, .ours, "shown at once on the device that offered")
        XCTAssertFalse(table.white.canOfferDraw)
        try await waitFor("the offer to reach the other device") { table.black.drawOffer == .theirs }
        XCTAssertEqual(table.game?.drawOffer, .white)
        XCTAssertFalse(table.black.canOfferDraw, "there is one to answer")
        XCTAssertNil(table.black.game.outcome)

        table.black.answerDraw(accepting: true)

        try await waitFor("both boards to end") { table.black.game.outcome != nil && table.white.game.outcome != nil }
        XCTAssertEqual(table.black.game.outcome, .agreement)
        XCTAssertEqual(table.white.game.outcome, .agreement)
        XCTAssertNil(table.white.drawOffer)
        XCTAssertEqual(table.game?.end, OnlineGame.End(kind: "agreement", winner: nil, ply: 3))
        XCTAssertNil(table.game?.drawOffer)

        // The better-rated player loses a little by drawing.
        let makerAfter = Elo.rating(1200, against: 1000, scoring: 0.5)
        let joinerAfter = Elo.rating(1000, against: 1200, scoring: 0.5)
        XCTAssertLessThan(makerAfter, 1200)
        try await waitFor("both ratings") { table.joined.rating != .unknown && table.made.rating != .unknown }
        XCTAssertEqual(table.made.rating, .changed(from: 1200, to: makerAfter))
        XCTAssertEqual(table.joined.rating, .changed(from: 1000, to: joinerAfter))
        XCTAssertNil(table.server.reports[table.code])
        XCTAssertEqual(table.maker.liveActivity.finished.map(\.headline), ["Draw by Agreement!"])
    }

    func testADrawDeclinedLeavesTheGameGoingAndTheNextOfferWaitsTwoMoves() async throws {
        let table = try await table()

        table.white.offerDraw()
        try await waitFor("the offer to reach the other device") { table.black.drawOffer == .theirs }
        table.black.answerDraw(accepting: false)

        XCTAssertNil(table.black.drawOffer, "put away at once on the device that answered")
        try await waitFor("the offerer to hear") { table.white.drawOffer == nil }
        XCTAssertNil(table.game?.drawOffer)
        XCTAssertEqual(table.game?.status, .playing)
        XCTAssertNil(table.white.game.outcome)
        XCTAssertFalse(table.white.canOfferDraw, "not again so soon")
        XCTAssertTrue(table.black.canOfferDraw, "the other player may")

        try await play(Array(opening.prefix(2)), at: table)

        try await waitFor("the wait to be over") { table.white.canOfferDraw }
        table.white.offerDraw()
        try await waitFor("the second offer to arrive") { table.black.drawOffer == .theirs }
    }

    /// Moving on is how a player says no without saying it; the offerer's own move leaves it.
    func testTheOpponentsMoveTurnsADrawOfferDown() async throws {
        let table = try await table()

        table.white.offerDraw()
        try await waitFor("the offer to arrive") { table.black.drawOffer == .theirs }
        try await play(Array(opening.prefix(1)), at: table)
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(table.black.drawOffer, .theirs, "White's own move leaves the offer standing")

        try await play([opening[1]], at: table)

        try await waitFor("the offer to go") { table.white.drawOffer == nil && table.black.drawOffer == nil }
        XCTAssertNil(table.game?.drawOffer)
        XCTAssertNil(table.white.game.outcome)
    }

    /// Two offers that cross are an agreement.
    func testOfferingWhileTheOthersOfferStandsAcceptsIt() async throws {
        let table = try await table()

        table.white.offerDraw()
        try await waitFor("the offer to reach the server") { table.game?.drawOffer == .white }
        try table.server.draw(.offer, in: table.code, by: "maker")

        try await waitFor("both boards to end") { table.black.game.outcome != nil && table.white.game.outcome != nil }
        XCTAssertEqual(table.white.game.outcome, .agreement)
        XCTAssertEqual(table.game?.end?.kind, "agreement")
    }

    /// The server keeps the wait between offers, whatever a device remembers: an offer it turns
    /// down is taken back off the screen.
    func testAnOfferTheServerTurnsDownIsTakenBack() async throws {
        let table = try await table()
        table.white.offerDraw()
        try await waitFor("the offer to arrive") { table.black.drawOffer == .theirs }
        table.black.answerDraw(accepting: false)
        try await waitFor("the offerer to hear") { table.white.drawOffer == nil }

        // The app was closed and opened again, and has forgotten when it last offered.
        table.white.stop()
        let back = try await table.joiner.lobby.resume()
        let white = table.joiner.play(back)
        XCTAssertTrue(white.canOfferDraw)
        white.offerDraw()
        XCTAssertEqual(white.drawOffer, .ours)

        try await waitFor("the offer to be taken back") { white.drawOffer == nil }
        XCTAssertNil(table.game?.drawOffer)
        XCTAssertNil(table.black.drawOffer)
    }

    // MARK: - The server's rules, asked directly

    func testTheServerRefusesWhatTheRealOneRefuses() async throws {
        let table = try await table()
        let server = table.server
        func refusal(_ body: () throws -> Void) -> InMemoryServer.Refused? {
            do { try body() } catch { return error as? InMemoryServer.Refused }
            return nil
        }

        XCTAssertEqual(refusal { try server.draw(.accept, in: table.code, by: "maker") }, .reason("noOffer"))
        XCTAssertEqual(refusal { try server.draw(.offer, in: table.code, by: "stranger") }, .reason("notYourGame"))
        XCTAssertEqual(refusal { try server.resign(table.code, by: "stranger") }, .reason("notYourGame"))
        XCTAssertEqual(refusal { try server.resign("NOSUCH", by: "maker") }, .notFound)
        XCTAssertNil(refusal { try server.draw(.decline, in: table.code, by: "maker") }, "nothing to decline is no harm")

        try server.draw(.offer, in: table.code, by: "maker")
        XCTAssertNil(refusal { try server.draw(.offer, in: table.code, by: "maker") }, "a retry is harmless")
        XCTAssertEqual(refusal { try server.draw(.accept, in: table.code, by: "maker") }, .reason("noOffer"),
                       "nobody accepts their own offer")
        try server.draw(.decline, in: table.code, by: "joiner")
        XCTAssertEqual(refusal { try server.draw(.offer, in: table.code, by: "maker") }, .reason("tooSoon"))

        try server.resign(table.code, by: "joiner")
        XCTAssertNil(refusal { try server.resign(table.code, by: "joiner") }, "a retry is harmless")
        XCTAssertEqual(refusal { try server.resign(table.code, by: "maker") }, .reason("notPlaying"))
        XCTAssertEqual(refusal { try server.draw(.offer, in: table.code, by: "maker") }, .reason("notPlaying"))
        XCTAssertEqual(server.games[table.code]?.end?.winner, .black)
    }

    /// An app that has not heard of the resignation may still send a move, or an end it saw:
    /// neither is a dispute, and the ratings stand.
    func testAMoveOrAReportAfterAResignationDisputesNothing() async throws {
        let table = try await table()
        try table.server.resign(table.code, by: "maker")
        XCTAssertEqual(table.game?.rated, true)

        XCTAssertThrowsError(try table.server.play(opening[0], ply: 0, in: table.code, by: "joiner"))
        try table.server.report(.resignation(winner: .white), ply: 0, in: table.code, by: "joiner")
        try table.server.report(.checkmate(winner: .black), ply: 0, in: table.code, by: "maker")

        XCTAssertEqual(table.game?.rated, true)
        XCTAssertEqual(table.game?.end?.kind, "resignation")
        XCTAssertEqual(table.server.players["joiner"]?.elo, 1016)
    }
}
