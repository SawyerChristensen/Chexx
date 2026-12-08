import Foundation
import HexChessCore
import HexChessFormats
import HexChessTestSupport
import Testing

/// A finished game's link (`SharedGame`): what Share sends, and what the app makes of whatever
/// link it is handed. Anyone can write one, so most of this is what is refused.
@Suite struct SharedGameTests {
    /// e5 Ng9 Nf4 Rh8 d5 Rd8 i4 Re8 g5 g6 Bxk7 Ri5 Bxh8+ Bxh8 Nxg6 Rh6 Nxi7#: White mates in nine.
    static let mate = [
        "e4 e5", "d9 g9", "h1 f4", "i8 h8", "d3 d5", "c8 d8", "i2 i4", "d8 e8", "g4 g5", "g7 g6", "f3 k7",
        "e8 i5", "k7 h8", "f9 h8", "f4 g6", "i5 h6", "g6 i7",
    ].map(Variant.glinski.move)

    /// The mate's link, as it was first written. If this changes, every link already sent has
    /// stopped opening: a variant's tiles and the order of its pieces are for good.
    static let mateLink =
        "https://owlorchard.com/hexchess/game?g=glinski&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw"

    /// One of each piece a pawn may become, as a link first wrote them. With `mateLink`, what the
    /// server's reading of a link is checked against (`Backend/cloudflare/test/unit/share.test.ts`).
    static let promotionsLink = "https://owlorchard.com/hexchess/game?g=glinski&m=10W20b2La3BH&e=d"

    func mate(plies: Int = SharedGameTests.mate.count) throws -> Game {
        try Game(.glinski, replaying: Array(Self.mate.prefix(plies)))
    }

    func link(_ query: String) -> URL {
        URL(string: "https://owlorchard.com/hexchess/game?" + query)!
    }

    // MARK: - Writing and reading

    @Test func aLinkIsWrittenAsItAlwaysWas() throws {
        let shared = try #require(SharedGame(try mate()))
        #expect(try shared.url().absoluteString == Self.mateLink)
        #expect(try SharedGame(url: URL(string: Self.mateLink)!) == shared)
    }

    @Test func aPromotionIsWrittenAsItAlwaysWas() throws {
        let moves = ["b1 b2 queen", "b7 b6 rook", "c2 c3 bishop", "c7 c6 knight"].map(Variant.glinski.move)
        let shared = SharedGame(variant: "glinski", moves: moves, ending: .agreement)
        #expect(try shared.url().absoluteString == Self.promotionsLink)
        #expect(try SharedGame(url: URL(string: Self.promotionsLink)!) == shared)
    }

    @Test func aFinishedGameIsPlayedAgainFromItsLink() throws {
        let game = try SharedGame(url: try #require(SharedGame(try mate())).url()).game()
        #expect(game.moves == Self.mate)
        #expect(game.outcome == .checkmate(winner: .white))
        #expect(game.lastMove?.notation == "Nxi7#")
    }

    /// Promotions among them, and captures en passant 2.0 would not allow.
    @Test func everyRecordedGamesMovesComeBackOutOfItsLink() throws {
        for v1 in Fixtures.v1Games {
            let shared = SharedGame(variant: "glinski", moves: v1.moves)
            #expect(try SharedGame(url: shared.url()) == shared)
        }
    }

    /// Three characters a move, and some forty for the rest.
    @Test func aLinkIsShortEnoughToSend() throws {
        let longest = try #require(Fixtures.v1Games.max { $0.moves.count < $1.moves.count })
        let link = try SharedGame(variant: "glinski", moves: longest.moves).url().absoluteString
        #expect(link.count == "https://owlorchard.com/hexchess/game?g=glinski&m=".count + 3 * longest.moves.count)
        #expect(link.last?.isLetter == true || link.last?.isNumber == true)
    }

    @Test(arguments: [
        (Outcome.resignation(winner: .black), 4, "e=rw"),
        (.resignation(winner: .white), 5, "e=rb"),
        (.agreement, 7, "e=d"),
        // Given up before the first move: no moves to write.
        (.resignation(winner: .black), 0, "g=glinski&e=rw"),
    ])
    func theLinkSaysHowThePlayersEndedIt(outcome: Outcome, plies: Int, ending: String) throws {
        let ended = try #require(try mate(plies: plies).ended(outcome)).game
        let url = try #require(SharedGame(ended)).url()
        #expect(url.absoluteString.hasSuffix(ending))

        let game = try SharedGame(url: url).game()
        #expect(game.outcome == outcome)
        #expect(game.moves.count == plies)
    }

    @Test func aGameStillGoingHasNoLink() throws {
        #expect(SharedGame(try mate(plies: 5)) == nil)
    }

    // MARK: - Who played

    @Test func theLinkCarriesWhoPlayed() throws {
        let sam = SharedGame.Player(name: "Sam", id: "Xk3v9QpL2mN8aB5cD7eF1gH4jK6r")
        let cpu = SharedGame.Player(name: "CPU (Hard)")
        let shared = try #require(SharedGame(try mate(), white: sam, black: cpu))

        let url = try shared.url()

        // No space or bracket for a message app to end the link at.
        #expect(url.absoluteString.contains("&w=Sam&wi=Xk3v9QpL2mN8aB5cD7eF1gH4jK6r&b=CPU%20%28Hard%29&m="))
        let read = try SharedGame(url: url)
        #expect(read == shared)
        #expect(read[.white] == sam && read[.black] == cpu)
    }

    @Test(arguments: ["Zoë & Ünal = #1?", "你好 +1", "a/b\\c%20d", "🦉 Owl", "x=y&m=000"])
    func anyNameComesBackAsItWas(name: String) throws {
        let shared = try #require(SharedGame(try mate(), white: .init(name: name), black: .init(name: name)))
        let read = try SharedGame(url: shared.url())
        #expect(read.white.name == name && read.black.name == name)
        #expect(read.moves == Self.mate)
    }

    @Test func aNameIsOneShortLine() {
        #expect(SharedGame.Player(name: "  Sam\nthe\tRook \u{0}").name == "Sam the Rook")
        #expect(SharedGame.Player(name: " \n ").name == nil)
        #expect(SharedGame.Player(name: String(repeating: "a", count: 300)).name?.count == SharedGame.Player.longestName)
    }

    /// An id goes in an address the app asks the server at, so only a real one's characters do.
    @Test(arguments: ["../me", "abc/def", "a b", "a?b=c", "", "é", String(repeating: "a", count: 129)])
    func anIDThatIsNotOneOfTheServersIsDropped(id: String) throws {
        #expect(SharedGame.Player(name: "Sam", id: id).id == nil)
        let read = try SharedGame(url: link("g=glinski&w=Sam&wi=\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)&e=rw"))
        #expect(read.white == SharedGame.Player(name: "Sam"))
    }

    // MARK: - What is refused

    @Test func anItemItDoesNotKnowIsPassedOver() throws {
        let url = URL(string: Self.mateLink.replacing("?g=", with: "?later=1&g=") + "&also")!
        #expect(try SharedGame(url: url).game().outcome == .checkmate(winner: .white))
    }

    /// Whatever is lost from its end, a link is never taken for a shorter game.
    @Test func aLinkCutShortIsRefused() throws {
        let resigned = try #require(try mate(plies: 6).ended(.resignation(winner: .white))).game
        let named = try #require(SharedGame(resigned, white: .init(name: "Sam", id: "abc"), black: .init(name: "Ada")))
        for whole in [Self.mateLink, try named.url().absoluteString] {
            for length in SharedGame.home.absoluteString.count..<whole.count {
                let cut = try #require(URL(string: String(whole.prefix(length))))
                #expect(throws: FormatError.self, "cut to \(cut)") { try SharedGame(url: cut).game() }
            }
        }
    }

    @Test func aVariantItDoesNotKnowIsRefused() {
        #expect(throws: FormatError.unknownVariant("shogi")) { try SharedGame(url: link("g=shogi&m=000")) }
        #expect(throws: FormatError.unknownVariant("shogi")) { try SharedGame(variant: "shogi", moves: []).url() }
        #expect(throws: FormatError.unknownVariant("shogi")) { try SharedGame(variant: "shogi", moves: []).game() }
    }

    /// Not the link's digits; half a move; a number past the board's last tile.
    @Test(arguments: ["!!!", "3N", "3Nv9", "zzz", "é00", "%20%20%20"])
    func movesThatCannotBeReadAreRefused(moves: String) {
        #expect { try SharedGame(url: link("g=glinski&m=\(moves)")) } throws: { error in
            if case FormatError.unreadableMove = error { true } else { false }
        }
    }

    /// Read, but not a game: a move from an empty tile, and one by the side whose turn it is not.
    @Test(arguments: ["f6 f7", "e7 e6"])
    func movesNobodyCouldBeginAreRefused(move: String) throws {
        let shared = SharedGame(variant: "glinski", moves: [Variant.glinski.move(move)], ending: .agreement)
        let read = try SharedGame(url: shared.url())
        #expect(read == shared)
        #expect(throws: FormatError.unreadableMove(move.replacing(" ", with: "-"))) { try read.game() }
    }

    @Test func movesOffTheBoardAreRefused() {
        let off = Move(from: Cell(index: 200), to: Cell(index: 3))
        #expect(throws: FormatError.self) { try SharedGame(variant: "glinski", moves: [off]).url() }
        #expect(throws: FormatError.self) { try SharedGame(variant: "glinski", moves: [off]).game() }
        let unknown = Move(from: Cell(index: 1), to: Cell(index: 3), promotion: PieceKind.ID(rawValue: 14))
        #expect(throws: FormatError.self) { try SharedGame(variant: "glinski", moves: [unknown]).url() }
        #expect(throws: FormatError.self) { try SharedGame(variant: "glinski", moves: [unknown]).game() }
    }

    @Test func aGameThatIsNotOverIsRefused() throws {
        let going = SharedGame(variant: "glinski", moves: Array(Self.mate.prefix(5)))
        #expect(throws: FormatError.unfinishedGame) { try SharedGame(url: going.url()).game() }
        #expect(throws: FormatError.unfinishedGame) { try SharedGame(url: link("g=glinski")).game() }
    }

    /// The board ended the game; its players cannot have ended it too. And only they resign.
    @Test func anEndingThatCannotBeIsRefused() throws {
        let mated = SharedGame(variant: "glinski", moves: Self.mate, ending: .agreement)
        #expect(throws: FormatError.notASharedGame) { try SharedGame(url: mated.url()).game() }
        let onTheBoard = SharedGame(variant: "glinski", moves: [], ending: .checkmate(winner: .white))
        #expect(throws: FormatError.self) { try onTheBoard.game() }
        #expect(throws: FormatError.notASharedGame) { try SharedGame(url: link("g=glinski&e=won")) }
    }

    @Test func aGameLongerThanAnyIsRefused() {
        let moves = String(repeating: "000", count: SharedGame.longestGame + 1)
        #expect(throws: FormatError.notASharedGame) { try SharedGame(url: link("g=glinski&m=\(moves)")) }
    }

    @Test(arguments: [
        "https://owlorchard.com/hexchess/game",
        "https://owlorchard.com/hexchess/game?",
        "https://owlorchard.com/hexchess/game?m=000",
        // After a `#`, where the game was before any link was sent: the server never saw it there.
        "https://owlorchard.com/hexchess/game#g=glinski&e=rw",
        "https://owlorchard.com/hexchess/game/more?g=glinski&e=rw",
        "https://owlorchard.com/hexchess/join/QWERTY",
        "https://owlorchard.com/hexchess?g=glinski&e=rw",
        "http://owlorchard.com/hexchess/game?g=glinski&e=rw",
        "https://hexchess.owlorchard.com/hexchess/game?g=glinski&e=rw",
        "https://example.com/?g=glinski&e=rw",
        "com.googleusercontent.apps.123:/oauth2redirect",
    ])
    func otherAddressesAreNotGames(address: String) {
        #expect(throws: FormatError.notASharedGame) { try SharedGame(url: URL(string: address)!) }
    }

    /// Passed on by hand, a link may come with its host in capitals, or a slash before the `?`.
    @Test(arguments: ["https://OwlOrchard.com/hexchess/game?g=glinski&e=rw", "https://owlorchard.com/hexchess/game/?g=glinski&e=rw"])
    func aLinkIsReadWithItsHostInAnyCase(address: String) throws {
        #expect(try SharedGame(url: URL(string: address)!).game().outcome == .resignation(winner: .black))
    }

    /// Moves no game has, each from a piece of the side to move, as the reader insists, and to
    /// anywhere at all: its own pieces, the kings, a promotion in the middle of the board. Shown
    /// or refused, never trapped on.
    @Test func movesNoGameHasAreNeverTrappedOn() throws {
        let kinds = Variant.glinski.pieces.map(\.id)
        for seed in UInt64(1)...300 {
            var random = SeededGenerator(seed: seed)
            var game = Game(.glinski)
            var moves: [Move] = []
            for _ in 0..<80 {
                guard let from = game.position.pieces(of: game.sideToMove).randomElement(using: &random)?.cell
                else { break }
                let move = Move(
                    from: from, to: Cell(index: Int.random(in: 0..<91, using: &random)),
                    promotion: Int.random(in: 0..<6, using: &random) == 0 ? kinds.randomElement(using: &random) : nil)
                guard let next = try? game.playing(trusting: move).game else { break }
                game = next
                moves.append(move)
            }
            let shared = SharedGame(variant: "glinski", moves: moves, ending: game.outcome == nil ? .agreement : nil)
            let read = try SharedGame(url: shared.url())
            #expect(read == shared)
            _ = try? read.game()
        }
    }
}
