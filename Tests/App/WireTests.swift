import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import UserNotifications
import XCTest
@testable import HexChess

/// What the app sends the Hex Chess server and reads back, against the examples in
/// `Tests/Support/Wire`, which the server's own tests read too (`test/worker/wire.test.ts`). A
/// request the app makes must be the example, key for key; an answer must read.
///
/// The examples are one game, recorded from `npm run dev`: Alice makes IIEHEI, Bob joins as White,
/// and Alice mates at the 16th move; both were 1000. The resignation and the draws are two games
/// more, of another alice and bob (`Tests/Support/Wire/README.md`).
@MainActor
final class WireTests: XCTestCase {
    private func example(_ name: String) throws -> Data {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../Support/Wire/\(name).json")
        return try Data(contentsOf: url)
    }

    private func decode<T: Decodable>(_ type: T.Type, from name: String) throws -> T {
        try HexChessAPI.decoder.decode(type, from: example(name))
    }

    /// `value` encoded as the app sends it, compared with the example as JSON, not as text.
    private func assertSends(_ value: some Encodable, as name: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let sent = try JSONSerialization.jsonObject(with: HexChessAPI.encoder.encode(value)) as? NSObject
        let expected = try JSONSerialization.jsonObject(with: example(name)) as? NSObject
        XCTAssertEqual(sent, expected, file: file, line: line)
    }

    // MARK: - Accounts

    func testASignInIsSentAsTheServerReadsIt() throws {
        let request = SessionRequest(
            proof: WireProof(.dev(name: "alice")), device: .init(secret: String(repeating: "A", count: 43)), legacy: nil)
        try assertSends(request, as: "session-request")
    }

    /// The fields `src/auth/gamecenter.ts` reads.
    func testAGameCenterProofCarriesWhatTheServerChecks() throws {
        let proof = GameCenterProof(publicKeyURL: "https://static.gc.apple.com/public-key/gc-prod-12.cer",
                                    signature: "c2ln", salt: "c2FsdA==", timestamp: 1_790_000_000_000,
                                    teamPlayerID: "T:1", bundleID: "SawyerChristensen.Chexx", displayName: "Hexie")
        let sent = try JSONSerialization.jsonObject(with: HexChessAPI.encoder.encode(WireProof(.gameCenter(proof))))
        let fields = try XCTUnwrap(sent as? [String: Any])

        XCTAssertEqual(Set(fields.keys), ["kind", "publicKeyURL", "signature", "salt", "timestamp", "teamPlayerID", "bundleID", "displayName"])
        XCTAssertEqual(fields["kind"] as? String, "gamecenter")
        XCTAssertEqual(fields["timestamp"] as? Int, 1_790_000_000_000)
    }

    func testTheSignInAnswerIsRead() throws {
        let answer = try decode(SignInAnswer.self, from: "session-answer")

        XCTAssertEqual(answer.happened, .new)
        XCTAssertNil(answer.legacy)
        XCTAssertFalse(answer.token.isEmpty)
        XCTAssertEqual(answer.expiry.timeIntervalSince1970, 1_796_526_395)
        XCTAssertEqual(answer.player.id, "08jR8Sj5jzGuBX5Xa7s4Aem7SfJB")
        XCTAssertEqual(answer.player.name, "alice")
        XCTAssertEqual(answer.player.elo, 1000)
        XCTAssertFalse(answer.player.isGuest)
        XCTAssertEqual(answer.player.providers, [.dev])
        XCTAssertEqual(answer.player.created?.timeIntervalSince1970 ?? 0, 1_796_483_195.871, accuracy: 0.001)
    }

    func testAProfileChangeAndThePlayerAfter() throws {
        try assertSends(ProfileChange(name: "Alice", country: "PL"), as: "profile-change")

        let player = try decode(ServerPlayer.self, from: "me")
        XCTAssertEqual(player.name, "Alice")
        XCTAssertEqual(player.country, "PL")
        XCTAssertNil(player.avatar)
        XCTAssertNil(player.photoURL)
    }

    func testAchievementsReportedAndKept() throws {
        let report = AchievementReport(unlocked: [AchievementID.hexceptionalWin.rawValue],
                                       progress: AchievementProgress(totalWins: 1, winningOpenings: ["f5f6"]))
        try assertSends(report, as: "achievements-report")

        let kept = try decode(AchievementsAnswer.self, from: "achievements-answer")
        XCTAssertEqual(kept.achievements, ["hexceptional_win": true])
        XCTAssertEqual(kept.progress, report.progress)
    }

    func testTheWinsOfThisDeviceReportedAndAddedUp() throws {
        let phone = "6F2C1C52-8A0B-4D0E-9B37-52C1D1B0A7E4"
        let report = AchievementReport(unlocked: [],
                                       progress: AchievementProgress(totalWins: 3, winningOpenings: ["f5f6"]),
                                       tally: WinTally(id: phone, wins: 2))
        try assertSends(report, as: "tally-report")

        let kept = try decode(AchievementsAnswer.self, from: "tally-answer")
        XCTAssertEqual(kept.progress, AchievementProgress(totalWins: 3, winningOpenings: ["f5f6"], tallies: [phone: 2]))
        // What stands in for the server offline keeps the same.
        XCTAssertEqual(AchievementProgress(totalWins: 1, winningOpenings: ["f5f6"]).adding(report), kept.progress)
    }

    func testTurnNotificationsForThisDevice() throws {
        try assertSends(DeviceRequest(kind: "apns", sandbox: true, turns: true), as: "device-request")
    }

    // MARK: - The Lock Screen

    func testALiveActivityIsFollowedAsTheServerReadsIt() throws {
        let token = "80" + String(repeating: "a1b2c3d4e5f60718293a4b5c6d7e8f90", count: 4)
            + "a1b2c3d4e5f60718293a4b5c6d7e8f"
        try assertSends(LiveActivityRequest(token: token, sandbox: true, opponentName: "Alice"),
                        as: "live-activity-request")
    }

    /// What the server pushes to the Lock Screen's activity, read as ActivityKit reads it, with a
    /// plain `JSONDecoder`, is the app's own `LiveGame` for the same game: the same board, last
    /// move, capture, check and end, and a date Foundation reads as the push's own time.
    func testTheServersLiveActivityPushesAreTheAppsOwnState() throws {
        struct Push: Decodable {
            struct APS: Decodable {
                let timestamp: Int
                let event: String
                let state: LiveGame
                enum CodingKeys: String, CodingKey { case timestamp, event, state = "content-state" }
            }
            let aps: APS
        }
        let pushes = try JSONDecoder().decode([String: Push].self, from: example("live-activity-pushes"))
        let moves = try decode(OnlineGame.self, from: "game-over").moves
        // Bob, as White, follows the game: the update after Alice's 8th move, Rxi2+, and the end
        // after her mate.
        for (event, plies) in [("update", 8), ("end", moves.count)] {
            let push = try XCTUnwrap(pushes[event], event).aps
            XCTAssertEqual(push.event, event)
            let game = try Game(.glinski, replaying: Array(moves.prefix(plies)))
            XCTAssertEqual(push.state, LiveGame(game, playedAs: .white, against: "Alice", at: push.state.lastUpdated), event)
            XCTAssertEqual(push.state.lastUpdated.timeIntervalSince1970, Double(push.timestamp), accuracy: 1, event)
        }
        XCTAssertNotNil(pushes["update"]?.aps.state.captured)
        XCTAssertNotNil(pushes["update"]?.aps.state.check)
        XCTAssertEqual(pushes["end"]?.aps.state.headline, "You lost")
    }

    /// A guest's `elo` is the server's starting figure, which counts for nothing.
    func testAGuestHasNoRating() throws {
        let guest = try HexChessAPI.decoder.decode(ServerPlayer.self, from: Data("""
            {"id": "g", "name": "", "country": "", "elo": 1000, "guest": true, "identities": []}
            """.utf8))
        XCTAssertTrue(guest.isGuest)
        XCTAssertNil(guest.elo)
    }

    // MARK: - Games

    func testAWaitingGameIsRead() throws {
        let game = try decode(OnlineGame.self, from: "game-waiting")

        XCTAssertEqual(game.code, "IIEHEI")
        XCTAssertEqual(game.status, .waiting)
        XCTAssertEqual(game.black.name, "Alice")
        XCTAssertEqual(game.black.country, "PL")
        XCTAssertEqual(game.black.rating, 1000)
        XCTAssertNil(game.white)
        XCTAssertEqual(game.moves, [])
        XCTAssertFalse(game.isRandomMatch)
        XCTAssertNil(game.rated)
    }

    /// The whole game, read from the server's numbers, is legal here and ends as the server said.
    func testAFinishedGameIsReadAndItsMovesPlayHere() throws {
        let game = try decode(OnlineGame.self, from: "game-over")

        XCTAssertEqual(game.status, .over)
        XCTAssertEqual(game.white?.name, "bob")
        XCTAssertEqual(game.moves.count, 16)
        XCTAssertEqual(game.end, OnlineGame.End(kind: "checkmate", winner: .black, ply: 16))
        XCTAssertEqual(game.rated, true)
        XCTAssertEqual(game.ratings?[.black], .init(before: 1000, after: 1016))
        XCTAssertEqual(game.ratings?[.white], .init(before: 1000, after: 984))
        let board = try Game(.glinski, replaying: game.moves)
        XCTAssertEqual(board.outcome, .checkmate(winner: .black))
    }

    func testAMoveAndTheEndAreSentAsTheServerReadsThem() throws {
        let game = try decode(OnlineGame.self, from: "game-over")

        try assertSends(MoveRequest(ply: 0, move: OnlineMoves.pair(for: game.moves[0])), as: "move-request")
        try assertSends(EndReport(ply: 16, outcome: Outcome.checkmate(winner: .black).wireName), as: "end-report")
    }

    func testTheGameSocketsFramesAreReadAndApplied() throws {
        let frames = try decode([GameFrame].self, from: "game-frames")
        guard frames.count == 6, case .game(var game) = frames[0] else { return XCTFail("\(frames)") }

        XCTAssertEqual(game.status, .waiting)
        game = try XCTUnwrap(game.applying(frames[1]))
        XCTAssertEqual(game.status, .playing)
        XCTAssertEqual(game.white?.name, "bob")
        game = try XCTUnwrap(game.applying(frames[2]))
        XCTAssertEqual(game.moves.count, 1)
        XCTAssertEqual(try OnlineMoves.pair(for: game.moves[0]), [41, 64])
        XCTAssertNil(game.applying(frames[2]), "a move out of turn waits for the next game frame")
        XCTAssertNil(game.drawOffer)
        game = try XCTUnwrap(game.applying(frames[3]))
        XCTAssertEqual(game.drawOffer, .white)
        XCTAssertEqual(game.status, .playing, "an offer ends nothing")
        game = try XCTUnwrap(game.applying(frames[4]))
        XCTAssertEqual(game.status, .over)
        XCTAssertEqual(game.end?.winner, .black)
        XCTAssertEqual(game.rated, true)
        XCTAssertEqual(game.ratings?[.black].after, 1016)
        XCTAssertNil(game.drawOffer, "no offer outlives the game")
        XCTAssertEqual(frames[5], .refused(ply: 0, reason: "notYourTurn"))
        XCTAssertNil(game.applying(frames[5]))
    }

    /// An offer gone, declined or left behind by a move, is the same frame with nobody's name.
    func testADrawFrameWithNobodyPutsTheOfferAway() throws {
        var game = try decode(OnlineGame.self, from: "game-draw-offered")
        let frame = try HexChessAPI.decoder.decode(GameFrame.self, from: Data(#"{"t": "draw", "by": null}"#.utf8))

        XCTAssertEqual(frame, .draw(by: nil))
        game = try XCTUnwrap(game.applying(frame))
        XCTAssertNil(game.drawOffer)
    }

    // MARK: - Giving a game up, and agreeing a draw

    func testAResignationAndADrawOfferAreSentAsTheServerReadsThem() throws {
        try assertSends(EmptyRequest(), as: "resign-request")
        try assertSends(DrawRequest(action: DrawAction.offer.rawValue), as: "draw-request")
        XCTAssertEqual(DrawAction.allCases.map(\.rawValue), ["offer", "accept", "decline"])
    }

    func testAGameWithADrawOnOfferIsRead() throws {
        let game = try decode(OnlineGame.self, from: "game-draw-offered")

        XCTAssertEqual(game.status, .playing)
        XCTAssertEqual(game.drawOffer, .white)
        XCTAssertEqual(game.moves.count, 2)
        XCTAssertNil(game.end)
        XCTAssertNil(try decode(OnlineGame.self, from: "game-over").drawOffer)
    }

    /// The ends only the server says: the app waits for them, and never reports one.
    func testAGameResignedAndAGameDrawnByAgreementAreRead() throws {
        let resigned = try decode(OnlineGame.self, from: "game-resigned")
        XCTAssertEqual(resigned.status, .over)
        XCTAssertEqual(resigned.end, OnlineGame.End(kind: "resignation", winner: .white, ply: 2))
        XCTAssertEqual(resigned.end?.madeByPlayers, .resignation(winner: .white))
        XCTAssertEqual(resigned.rated, true)
        XCTAssertEqual(resigned.ratings?[.white], .init(before: 1000, after: 1016))

        let drawn = try decode(OnlineGame.self, from: "game-drawn")
        XCTAssertEqual(drawn.end, OnlineGame.End(kind: "agreement", winner: nil, ply: 0))
        XCTAssertEqual(drawn.end?.madeByPlayers, .agreement)
        XCTAssertEqual(drawn.ratings?[.black], .init(before: 984, after: 985))

        XCTAssertNil(try decode(OnlineGame.self, from: "game-over").end?.madeByPlayers, "the board ended that one")
    }

    /// An offer too soon after the last comes back as a move refused does: 409, `refused`.
    func testADrawOfferRefusedIsARefusal() throws {
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: example("draw-refused")) as? [String: Any])

        XCTAssertEqual(body["reason"] as? String, "tooSoon")
        XCTAssertEqual(ServerError(status: 409, error: try XCTUnwrap(body["error"] as? String)),
                       .refused(status: 409, error: "refused"))
    }

    func testRandomMatchsFramesAreRead() throws {
        let frames = try decode([QueueFrame].self, from: "queue-frames")

        XCTAssertEqual(frames.map(\.t), ["waiting", "matched"])
        XCTAssertEqual(frames.first?.outlook, MatchOutlook(playersToday: 38, usualWait: .seconds(95)))
        XCTAssertEqual(frames.last?.code, "ADCKOY")
    }

    /// The server says null where it cannot tell, and one from before December 2026 nothing at all.
    func testAWaitTheServerSaysNothingOfIsRead() throws {
        for json in [#"{"t":"waiting","players":null,"wait":null}"#, #"{"t":"waiting"}"#] {
            let frame = try HexChessAPI.decoder.decode(QueueFrame.self, from: Data(json.utf8))
            XCTAssertEqual(frame.t, "waiting")
            XCTAssertEqual(frame.outlook, MatchOutlook())
        }
    }

    // MARK: - Players

    func testTheLeaderboardAndAPlayerAreRead() throws {
        let board = try decode(LeaderboardAnswer.self, from: "leaderboard")
        XCTAssertEqual(board.rows.map(\.name), ["Alice", "bob"])
        XCTAssertEqual(board.rows.map(\.elo), [1016, 984])
        XCTAssertEqual(board.rows.map(\.rank), [1, 2])

        let player = try decode(PublicPlayer.self, from: "player")
        XCTAssertEqual(player.name, "bob")
        XCTAssertNil(player.avatar)
    }

    /// A photo is at the same address for everyone, and a new version at a new one.
    func testAPhotosAddress() {
        let api = HexChessAPI(base: URL(string: "http://127.0.0.1:8787/v1")!, secret: .inMemory())
        XCTAssertEqual(api.avatarURL(of: "abc", version: "v2").absoluteString, "http://127.0.0.1:8787/v1/avatars/abc/v2")
    }

    // MARK: - Notifications

    /// Every notification the server sends about a game (`pushes.json`: a move, the move that ends
    /// it, a resignation, a draw offered and one accepted, each with the opponent's name and
    /// without) names its game, and its words are a key in the app's catalog, in every language the
    /// app speaks, with the name in each where the English has it. iOS shows a key it cannot find as
    /// it stands, in English.
    func testEveryGameNotificationNamesItsGameInEveryLanguage() throws {
        let pushes = try XCTUnwrap(
            JSONSerialization.jsonObject(with: example("pushes")) as? [String: [String: [AnyHashable: Any]]])
        let languages = Bundle.main.localizations.filter { $0 != "Base" }
        XCTAssertEqual(pushes.count, 5)
        XCTAssertGreaterThanOrEqual(languages.count, 34)

        for (news, versions) in pushes {
            for (version, payload) in versions {
                XCTAssertEqual(GameNotification.game(in: payload), "IIEHEI", "\(news), \(version)")
                let alert = try XCTUnwrap((payload["aps"] as? [String: Any])?["alert"] as? [String: Any])
                let key = try XCTUnwrap(alert["loc-key"] as? String, "\(news), \(version)")
                let names = (alert["loc-args"] as? [String])?.count ?? 0
                for language in languages {
                    let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
                    let words = try XCTUnwrap(Bundle(path: path)).localizedString(forKey: key, value: "⟨missing⟩", table: nil)
                    XCTAssertNotEqual(words, "⟨missing⟩", "\(language) has no words for “\(key)”")
                    XCTAssertEqual(words.matches(of: #/%(\d+\$)?@/#).count, names, "\(language): “\(words)”")
                }
            }
        }
        XCTAssertNil(GameNotification.game(in: ["aps": [:]]))
        XCTAssertNil(GameNotification.game(in: ["gameId": ""]))
    }

    /// A move's notification (the opponent moved, or made the move that ended the game) sounds as
    /// a piece put down, a file the app carries (`AppBundleTests`), and while the app is open comes
    /// as a banner alone, since the app plays the piece itself. A resignation, the player's win,
    /// sounds as the game's win, and a draw offered or accepted as the phone does, open or not.
    func testAMoveSoundsAsAPieceUnlessTheAppIsOpenAndAResignationAsAWin() throws {
        let pushes = try XCTUnwrap(
            JSONSerialization.jsonObject(with: example("pushes")) as? [String: [String: [AnyHashable: Any]]])
        for (news, versions) in pushes {
            let isMove = news == "turn" || news == "over"
            let expected = isMove ? NotificationManager.Sound.move.rawValue
                : news == "resigned" ? NotificationManager.Sound.win.rawValue : "default"
            for (version, payload) in versions {
                let sound = (payload["aps"] as? [String: Any])?["sound"] as? String
                XCTAssertEqual(sound, expected, "\(news), \(version)")
                XCTAssertEqual(
                    GameNotification.presentation(of: payload),
                    isMove ? [.banner, .list] : [.banner, .list, .sound], "\(news), \(version)")
            }
        }
        XCTAssertEqual(GameNotification.presentation(of: ["aps": ["sound": "default"]]), [])
    }
}
