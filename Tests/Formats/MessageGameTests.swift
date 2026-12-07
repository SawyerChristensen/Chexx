import Foundation
import HexChessCore
import HexChessFormats
import HexChessTestSupport
import Testing

/// Two devices playing over iMessage. "black" sent the invitation; "white" accepted it.
@Suite struct MessageGameTests {
    let glinski = Variant.glinski

    /// The three shortest recorded games of each kind of ending, and of games still going. Every
    /// game would take a minute: a debug build replays them slowly, and each test replays twice.
    static let endings: [Int] = ["checkmate", "stalemate", "threefold", "fiftyMove", "check", "ongoing"]
        .flatMap { status in
            Fixtures.v1Games.indices
                .filter { Fixtures.v1Games[$0].status == status }
                .sorted { Fixtures.v1Games[$0].hexPgn.count < Fixtures.v1Games[$1].hexPgn.count }
                .prefix(3)
        }

    /// What arrives on `viewer`'s device.
    func received(_ url: URL, by viewer: String) throws -> MessageGame {
        let link = try #require(MessageLink(url: url))
        return try #require(MessageGame(link, viewerID: viewer, viewerSentIt: false))
    }

    /// A bubble as 1.x builds it (`MessagesViewController.encodeMoves` in `v1-final`).
    func urlFrom1x(_ hexPgn: [UInt8], blackPlayerID: String = "black", over: Bool = false) -> URL {
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "hexPgn", value: Data(hexPgn).base64EncodedString()),
            URLQueryItem(name: "blackPlayerID", value: blackPlayerID),
        ]
        if over { components.queryItems?.append(URLQueryItem(name: "over", value: "1")) }
        return components.url!
    }

    // MARK: - Starting

    @Test func whoeverInvitesPlaysBlack() throws {
        let url = try #require(try MessageGame.invitation(from: "black").url())
        #expect(url == urlFrom1x([]))

        let mine = try received(url, by: "black")
        #expect(mine.side == .black)
        #expect(!mine.isMyTurn)

        let theirs = try received(url, by: "white")
        #expect(theirs.side == .white)
        #expect(theirs.isMyTurn)
        #expect(theirs.game.moves.isEmpty)
    }

    // MARK: - Invited from the app

    /// What arrives on a device: sent from it, or from the other person.
    func bubble(_ url: URL, sentByViewer: Bool) throws -> MessageGame {
        let link = try #require(MessageLink(url: url))
        // An id the bubble never names: the side comes from who sent it.
        return try #require(MessageGame(link, viewerID: UUID().uuidString, viewerSentIt: sentByViewer))
    }

    /// The app's invitation names no id, and reads as 1.x writes a bubble.
    @Test func anInvitationFromTheAppIsBlacksAndReadsAs1xWrites() throws {
        let url = try #require(try MessageGame.invitationFromTheApp.url())
        #expect(url == urlFrom1x([], blackPlayerID: MessageGame.inviter))

        let sender = try bubble(url, sentByViewer: true)
        #expect(sender.side == .black)
        #expect(!sender.isMyTurn)

        let friend = try bubble(url, sentByViewer: false)
        #expect(friend.side == .white)
        #expect(friend.isMyTurn)
    }

    /// Each bubble reads, on the device that sent it, as the sender's side and not their turn, and
    /// on the other as the other side's turn. A friend on 1.x compares ids: invited, they play White.
    @Test(arguments: [159, 98])
    func aGameInvitedFromTheAppIsPlayedThrough(index: Int) throws {
        let v1 = Fixtures.v1Games[index]
        var url = try #require(try MessageGame.invitationFromTheApp.url())
        #expect(try received(url, by: "white").side == .white)

        for move in v1.moves {
            let sent = try bubble(url, sentByViewer: true)
            #expect(!sent.isMyTurn)

            var game = try bubble(url, sentByViewer: false)
            #expect(game.isMyTurn)
            #expect(game.side == sent.side.opponent)
            #expect(game.play(move) != nil)
            url = try #require(try game.link.url())
            #expect(MessageLink(url: url)?.blackPlayerID == MessageGame.inviter)
        }
        let last = try bubble(url, sentByViewer: false)
        #expect(last.game.moves == v1.moves)
    }

    @Test func aMoveOutOfTurnIsRefused() throws {
        var black = try received(urlFrom1x([]), by: "black")
        #expect(black.play(glinski.move("f5 f6")) == nil)
        #expect(black.game.moves.isEmpty)

        var white = try received(urlFrom1x([]), by: "white")
        #expect(white.play(glinski.move("f5 f7")) == nil)
        #expect(white.play(glinski.move("f5 f6")) != nil)
        #expect(!white.isMyTurn)
    }

    @Test func aBubbleNobodyCouldHavePlayedIsNotAGame() throws {
        // A move from an empty tile.
        let link = MessageLink(moves: [glinski.move("f6 f7")], blackPlayerID: "black")
        #expect(MessageGame(link, viewerID: "white", viewerSentIt: false) == nil)
    }

    @Test func theLastMoveCanBeShownBeingPlayed() throws {
        var white = try received(urlFrom1x([]), by: "white")
        #expect(white.beforeLastMove.moves.isEmpty)
        _ = white.play(glinski.move("f5 f6"))
        #expect(white.beforeLastMove.moves.isEmpty)
        #expect(white.game.moves == [glinski.move("f5 f6")])
    }

    // MARK: - Whole games

    /// Both devices on 2.0, bubble by bubble: each reads on the other device as that device's turn,
    /// and is the bubble 1.x would have sent. Short games only, since each bubble replays the game.
    @Test(arguments: [159, 190, 98])
    func twoDevicesPlayARecordedGame(index: Int) throws {
        let v1 = Fixtures.v1Games[index]
        var url = try #require(try MessageGame.invitation(from: "black").url())

        for (ply, move) in v1.moves.enumerated() {
            let mover = ply.isMultiple(of: 2) ? "white" : "black"
            let waiter = ply.isMultiple(of: 2) ? "black" : "white"
            #expect(try !received(url, by: waiter).isMyTurn)

            var game = try received(url, by: mover)
            #expect(game.isMyTurn)
            #expect(game.play(move) != nil)
            url = try #require(try game.link.url())
            // A bubble's picture is drawn from the side of whoever looks, which the bubble alone
            // must say as the game does: its sender's own side, and for the other the other's.
            #expect(MessageBubble.viewer(of: game.link, isFromMe: true) == game.side)
            #expect(try MessageBubble.viewer(of: game.link, isFromMe: false) == received(url, by: waiter).side)
            let won = ply == v1.moves.count - 1 && v1.winner != nil
            #expect(url == urlFrom1x(Array(v1.hexPgn.prefix(3 + ply * 2)), over: won))
            #expect(game.isWon == won)
        }
        #expect(try !received(url, by: "white").isMyTurn)
        #expect(try !received(url, by: "black").isMyTurn)
    }

    /// Recorded games, from the last bubble before the end: the last move is played on 2.0 and read
    /// on the other device. The earlier moves may have come from a friend on 1.x.
    @Test(arguments: Self.endings)
    func aRecordedGameEndsTheSameOnBothDevices(index: Int) throws {
        let v1 = Fixtures.v1Games[index]
        let mover = v1.moves.count.isMultiple(of: 2) ? "black" : "white"
        let waiter = mover == "white" ? "black" : "white"

        var game = try received(urlFrom1x(Array(v1.hexPgn.dropLast(2))), by: mover)
        #expect(game.isMyTurn)
        #expect(game.play(v1.moves.last!) != nil)
        let url = try #require(try game.link.url())
        #expect(url == urlFrom1x(v1.hexPgn, over: v1.winner != nil))

        let other = try received(url, by: waiter)
        #expect(other.game.moves == v1.moves)
        #expect(other.game.outcome == game.game.outcome)
        #expect(game.game.outcome?.winner.map { $0 == .white ? "white" : "black" } == v1.winner)
        #expect(game.isWon == (v1.winner != nil))
        #expect(!other.isWon)
        #expect(other.isMyTurn == (other.game.outcome == nil))
    }

    // MARK: - Endings

    /// Knights out and back twice: the third time the opening position comes round is a draw.
    func repetition() throws -> MessageGame {
        var white = try received(urlFrom1x([]), by: "white")
        var black = try received(urlFrom1x([]), by: "black")
        for move in ["d1 c3", "d9 c6", "c3 d1", "c6 d9", "d1 c3", "d9 c6", "c3 d1", "c6 d9"] {
            if white.isMyTurn {
                #expect(white.play(glinski.move(move)) != nil)
                black = try received(try #require(try white.link.url()), by: "black")
            } else {
                #expect(black.play(glinski.move(move)) != nil)
                white = try received(try #require(try black.link.url()), by: "white")
            }
        }
        return black
    }

    @Test func aDrawIsNotSentAsAWin() throws {
        let black = try repetition()
        #expect(black.game.outcome == .repetition)
        #expect(!black.isWon)
        #expect(!black.isMyTurn)
        #expect(!black.link.isOver)
        #expect(MessageBubble(black.link, isFromMe: true) == .drawn(.repetition))
        #expect(MessageBubble(black.link, isFromMe: false) == .drawn(.repetition))
    }

    // MARK: - Resigning

    /// Either person may give the game up once a move has been made. The bubble has the moves of
    /// the one before it and names who resigned, and both devices read it as the other's win.
    @Test func aResignationEndsTheGameOnBothDevices() throws {
        var white = try received(urlFrom1x([]), by: "white")
        #expect(!white.canResign, "a bubble with no moves is an invitation")
        #expect(white.resign() == nil)
        _ = white.play(glinski.move("f5 f6"))

        var black = try received(try #require(try white.link.url()), by: "black")
        #expect(black.resign() != nil)
        #expect(black.game.outcome == .resignation(winner: .white))
        #expect(!black.isWon && !black.isMyTurn && !black.canResign)
        #expect(black.game.moves == [glinski.move("f5 f6")], "resigning is no move")
        #expect(black.beforeLastMove.outcome == nil)
        #expect(black.beforeLastMove.moves == black.game.moves)

        let url = try #require(try black.link.url())
        let link = try #require(MessageLink(url: url))
        #expect(link.resigned == .black)
        #expect(!link.isOver, "1.x reads `over` as the sender's win")

        let theirs = try received(url, by: "white")
        #expect(theirs.side == .white)
        #expect(theirs.isWon)
        #expect(theirs.game.outcome == .resignation(winner: .white))
        #expect(MessageBubble(link, isFromMe: true) == .won(by: .white, isMine: false))
        #expect(MessageBubble(link, isFromMe: false) == .won(by: .white, isMine: true))
    }

    /// Whoever is waiting for the other's move may resign too. Then the bubble's sender did not
    /// make its last move, and the bubble alone must still say which side each person is on.
    @Test func aResignationWhileWaitingIsStillItsSendersBubble() throws {
        var white = try received(urlFrom1x([]), by: "white")
        _ = white.play(glinski.move("f5 f6"))
        #expect(white.resign() != nil)

        var link = white.link
        #expect(link.resigned == .white)
        #expect(MessageBubble.viewer(of: link, isFromMe: true) == .white)
        #expect(MessageBubble.viewer(of: link, isFromMe: false) == .black)
        #expect(MessageBubble(link, isFromMe: false) == .won(by: .black, isMine: true))

        // A game the app invited to names no ids: there the side comes from the sender alone.
        link.blackPlayerID = MessageGame.inviter
        let url = try #require(try link.url())
        #expect(try bubble(url, sentByViewer: true).side == .white)
        #expect(try bubble(url, sentByViewer: false).side == .black)
        #expect(try bubble(url, sentByViewer: false).isWon)
    }

    /// To a friend on 1.x a resignation is the bubble before it over again: the same items, byte
    /// for byte, and after them one that 1.x passes over.
    @Test func aResignationReadsOn1xAsTheGameAsItStood() throws {
        var white = try received(urlFrom1x([]), by: "white")
        _ = white.play(glinski.move("f5 f6"))
        let before = try #require(try white.link.url())
        #expect(MessageLink(url: before)?.resigned == nil)

        _ = white.resign()
        let url = try #require(try white.link.url())
        #expect(url.absoluteString == before.absoluteString + "&resigned=white")
    }

    // MARK: - Bubbles

    @Test func anInvitationSaysWhoSentIt() {
        let link = MessageGame.invitation(from: "black")
        #expect(MessageBubble(link, isFromMe: true) == .invitation(isFromMe: true))
        #expect(MessageBubble(link, isFromMe: false) == .invitation(isFromMe: false))
        #expect(!MessageBubble(link, isFromMe: true).isGameOver)
        // Whoever invites plays Black, and sees the invitation's picture from Black's side.
        #expect(MessageBubble.viewer(of: link, isFromMe: true) == .black)
        #expect(MessageBubble.viewer(of: link, isFromMe: false) == .white)
    }

    @Test func aMoveIsTheOtherPersonsTurn() throws {
        var white = try received(urlFrom1x([]), by: "white")
        _ = white.play(glinski.move("f5 f6"))
        #expect(MessageBubble(white.link, isFromMe: true) == .turn(next: .black, isMine: false))
        #expect(MessageBubble(white.link, isFromMe: false) == .turn(next: .black, isMine: true))
    }

    /// Reads each bubble the way 1.x's transcript does (`transcriptState(for:in:)` in `v1-final`),
    /// except a draw, which 1.x cannot show.
    @Test(arguments: Self.endings)
    func readsAsThe1xTranscriptDid(index: Int) throws {
        let v1 = Fixtures.v1Games[index]
        let link = try #require(MessageLink(url: urlFrom1x(v1.hexPgn, over: v1.winner != nil)))
        let next: Side = v1.moves.count.isMultiple(of: 2) ? .white : .black

        for isFromMe in [true, false] {
            let bubble = MessageBubble(link, isFromMe: isFromMe)
            switch v1.status {
            case "threefold": #expect(bubble == .drawn(.repetition))
            case "fiftyMove": #expect(bubble == .drawn(.quietMoveLimit))
            case "checkmate", "stalemate": #expect(bubble == .won(by: next.opponent, isMine: isFromMe))
            default: #expect(bubble == .turn(next: next, isMine: !isFromMe))
            }
        }
    }

    @Test func believesTheSenderWhenTheRulesHereSeeNoEnding() throws {
        // 1.x said it was over; these rules see an ordinary position.
        let link = try #require(MessageLink(url: urlFrom1x(Fixtures.v1Games[0].hexPgn.prefix(3).map { $0 }, over: true)))
        #expect(MessageBubble(link, isFromMe: true) == .won(by: .white, isMine: true))
        #expect(MessageBubble(link, isFromMe: false) == .won(by: .white, isMine: false))
    }
}
