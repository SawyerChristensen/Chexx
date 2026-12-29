import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// A past game opened from the profile's Game History (`GameReview`), and what the list says of it.
@MainActor
final class GameReviewTests: XCTestCase {
    private func record(
        _ opponent: GameRecord.Opponent, side: Side?, plies: Int = 17, outcome: Outcome? = nil, playedAt: Date = .now
    ) -> GameRecord {
        let moves = Array(TestGames.whiteMatesInNine.prefix(plies))
        return GameRecord(
            variant: "glinski", opponent: opponent, side: side, moves: moves,
            outcome: outcome ?? (plies == 17 ? .checkmate(winner: .white) : nil), startedAt: playedAt, playedAt: playedAt)
    }

    private func account(_ player: ServerPlayer? = nil) -> Account {
        let defaults = UserDefaults(suiteName: "GameReviewTests")!
        defaults.removePersistentDomain(forName: "GameReviewTests")
        return Account(backend: FakeAccountBackend(player: player), defaults: defaults)
    }

    // MARK: - The board

    func testItIsSeenFromTheSideThePlayerHadAndTakesNoMoves() throws {
        for (side, plies) in [(Side.white, 17), (.black, 17), (.white, 6), (.black, 5)] {
            let controller = try XCTUnwrap(GameReview(record(.cpu(level: "hard"), side: side, plies: plies))).controller

            XCTAssertEqual(controller.orientation, side)
            XCTAssertEqual(controller.shownPly, plies, "it opens as the game was left")
            for ply in [plies, 0, 2] {
                controller.show(ply: ply)
                XCTAssertEqual(controller.movableSides, [], "\(side) after \(ply) of \(plies)")
                controller.play(TestGames.whiteMatesInNine[min(ply, plies - 1)])
            }
            XCTAssertEqual(controller.game.moves.count, plies, "a move on the board changes nothing")
            XCTAssertEqual(controller.mode.actions, [], "nothing but the step buttons")
        }
    }

    func testItIsSteppedThroughFromEndToEnd() throws {
        let controller = try XCTUnwrap(GameReview(record(.passAndPlay, side: nil))).controller
        XCTAssertEqual(controller.orientation, .white, "White's side, where both were played here")
        for ply in stride(from: 16, through: 0, by: -1) {
            controller.step(by: -1)
            XCTAssertEqual(controller.shownPly, ply)
            XCTAssertEqual(controller.orientation, .white, "the board does not turn as in the game itself")
        }
        for ply in 1...17 {
            controller.step(by: 1)
            XCTAssertEqual(controller.shownPly, ply)
        }
        XCTAssertNil(controller.reviewed)
    }

    // MARK: - Who played

    func testThePlayerSitsWhereTheySatAndTheOpponentAcross() throws {
        let review = try XCTUnwrap(GameReview(record(.cpu(level: "extraHard"), side: .black)))
        let seats = GameSeats(review: review, account: account())
        XCTAssertEqual(seats.white.name, "Brutal CPU")
        XCTAssertFalse(seats.white.isCPU, "its name says so: no chip before it")
        XCTAssertEqual(seats.black.name, "You")
        XCTAssertFalse(seats.black.isCPU)
        XCTAssertNil(seats.black.rating, "nothing is at stake")
    }

    func testAGameInMessagesNamesNobody() throws {
        let game = record(.messages, side: .white)
        XCTAssertEqual(game.opponentName, "iMessage opponent")
        XCTAssertNil(game.kind)
        let review = try XCTUnwrap(GameReview(game))
        XCTAssertEqual(GameSeats(review: review, account: account()).black.name, "iMessage opponent")
        XCTAssertFalse(try game.text().contains("n="), "nor does its file")
    }

    func testTwoPeopleAtOneDeviceAreTheirColours() throws {
        let review = try XCTUnwrap(GameReview(record(.passAndPlay, side: nil)))
        let seats = GameSeats(review: review, account: account())
        XCTAssertEqual([seats.white.name, seats.black.name], [Side.white, .black].map(GameSeats.name(of:)))
    }

    /// Only a friend's photo is asked for: a stranger's record has no id to ask by.
    func testAFriendsPhotoIsAskedForAndAStrangersIsNot() async throws {
        let url = PlayerPhoto.url(URL(string: "https://example.com/ada.jpg")!)
        var asked: [String] = []
        func lookUp(_ id: String) async -> PlayerProfile? {
            asked.append(id)
            return PlayerProfile(name: "Ada", photo: url)
        }
        let friend = try XCTUnwrap(GameReview(record(
            .online(.init(name: "Ada", id: "ada"), code: "ABCDEF", isRandomMatch: false), side: .white)))
        await friend.findOpponent(profile: lookUp)
        XCTAssertEqual(GameSeats(review: friend, account: account()).black.photo, url)

        let stranger = try XCTUnwrap(GameReview(record(
            .online(.init(name: "Bo"), code: "GHIJKL", isRandomMatch: true), side: .white)))
        await stranger.findOpponent(profile: lookUp)
        XCTAssertNil(stranger.opponentPhoto)
        XCTAssertEqual(asked, ["ada"])
    }

    // MARK: - Sharing

    private func shared(_ record: GameRecord) throws -> SharedGame? {
        let review = try XCTUnwrap(GameReview(record))
        let sam = account(.signedIn("sam", name: "Sam", [.gameCenter]))
        sam.rename(to: "Sam") // as the launch's sign-in does, a moment later
        let seats = GameSeats(review: review, account: sam)
        return try review.share(naming: seats).map { try XCTUnwrap(SharedGame(url: $0.link)) }
    }

    /// The link is the one its game-over card would have sent: every move, and both players.
    func testAFinishedGameIsSharedAsItsLink() throws {
        let friend = GameRecord.Opponent.online(.init(name: "Ada", id: "ada"), code: "ABCDEF", isRandomMatch: false)
        let link = try XCTUnwrap(shared(record(friend, side: .black)))
        XCTAssertEqual(link.moves, TestGames.whiteMatesInNine)
        XCTAssertEqual(link.white, .init(name: "Ada", id: "ada"))
        XCTAssertEqual(link.black, .init(name: "Sam", id: "sam"))

        let given = try XCTUnwrap(shared(record(
            .cpu(level: "hard"), side: .white, plies: 4, outcome: .resignation(winner: .black))))
        XCTAssertEqual(try given.game().outcome, .resignation(winner: .black))
        XCTAssertEqual(given.black, .init(name: "Hard CPU"))
    }

    func testAGameInMessagesIsSharedWithoutWhomItWasAgainst() throws {
        let link = try XCTUnwrap(shared(record(.messages, side: .white)))
        XCTAssertEqual(link.white.name, "Sam")
        XCTAssertEqual(link.black, .init())
    }

    /// A stranger from Random Match by name, as on their board, and never by id.
    func testAStrangerIsSharedByNameAlone() throws {
        let link = try XCTUnwrap(shared(record(
            .online(.init(name: "Bo"), code: "GHIJKL", isRandomMatch: true), side: .white)))
        XCTAssertEqual(link.black, .init(name: "Bo"))
    }

    func testAGameNeverFinishedHasNoLink() throws {
        XCTAssertNil(try shared(record(.passAndPlay, side: nil, plies: 6)))
    }

    // MARK: - The list's words

    func testTheResultIsThePlayers() {
        XCTAssertEqual(record(.messages, side: .white).result, .won)
        XCTAssertEqual(record(.messages, side: .black).result, .lost)
        XCTAssertEqual(record(.messages, side: .black, plies: 4).result, .unfinished)
        XCTAssertEqual(record(.messages, side: .black, plies: 4, outcome: .agreement).result, .drawn)
        XCTAssertEqual(record(.messages, side: .black, plies: 4, outcome: .resignation(winner: .black)).result, .won)
        guard case .score("1–0", let words) = record(.passAndPlay, side: nil).result else {
            return XCTFail("expected the score, where both sides were played here")
        }
        XCTAssertFalse(words.isEmpty)
    }

    func testTheCPUIsNamedByItsLevel() {
        XCTAssertEqual(
            ["easy", "medium", "hard", "extraHard"].map { record(.cpu(level: $0), side: .white).opponentName },
            ["Easy CPU", "Medium CPU", "Hard CPU", "Brutal CPU"])
    }

    func testEachKindOfGameSaysHowItWasPlayed() {
        func kind(_ opponent: GameRecord.Opponent) -> String? { record(opponent, side: .white).kind }
        XCTAssertNil(kind(.cpu(level: "easy")), "its name has said so")
        XCTAssertEqual(kind(.online(.init(), code: "A", isRandomMatch: true)), "Random Match")
        XCTAssertEqual(kind(.online(.init(), code: "A", isRandomMatch: false)), "Private Match")
        XCTAssertEqual(kind(.nearby(.init(), isSharePlay: false)), "Bluetooth")
        XCTAssertEqual(kind(.nearby(.init(), isSharePlay: true)), "SharePlay")
        XCTAssertEqual(record(.nearby(.init(), isSharePlay: false), side: .white).opponentName, "Unknown Player")
    }

    func testARecordThatIsNoGameDoesNotOpen() {
        XCTAssertNil(GameReview(GameRecord(
            variant: "shogi", opponent: .passAndPlay, side: nil, moves: [], startedAt: .now, playedAt: .now)))
    }
}
