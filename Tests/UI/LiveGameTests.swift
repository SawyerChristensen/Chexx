import Foundation
import HexChessCore
import HexChessTestSupport
import Testing
@testable import HexChessUI

/// What the Lock Screen and the Dynamic Island are told about an online game, and say about it.
struct LiveGameTests {
    let variant = Variant.glinski
    /// White mates in nine: Bxk7 captures, and Nxi7 mates.
    let mate = [
        "e4 e5", "d9 g9", "h1 f4", "i8 h8", "d3 d5", "c8 d8", "i2 i4", "d8 e8", "g4 g5",
        "g7 g6", "f3 k7", "e8 i5", "k7 h8", "f9 h8", "f4 g6", "i5 h6", "g6 i7",
    ]

    func cell(_ name: String) -> Cell { variant.board.cell(named: name)! }

    func game(_ moves: ArraySlice<String>) throws -> Game {
        var game = Game(variant)
        for move in moves { game = try game.playing(variant.move(move)).game }
        return game
    }

    @Test func theBoardIsEveryTileAndEveryPiece() throws {
        let start = Game(variant)
        let live = LiveGame(start, playedAs: .white, against: "Sam")

        #expect(live.board.count == variant.board.cellCount)
        let shown = live.pieces(in: variant)
        #expect(shown.map(\.cell) == start.position.pieces.map(\.cell))
        #expect(shown.map(\.piece) == start.position.pieces.map(\.piece))
        #expect(live.board.filter(\.isUppercase).count == 18)
        #expect(live.board.filter(\.isLowercase).count == 18)
    }

    @Test func beforeTheFirstMove() {
        let white = LiveGame(Game(variant), playedAs: .white, against: "Sam")
        #expect(white.isYourMove)
        #expect(white.headline == "Your turn!")
        #expect(white.shortStatus == "Your turn!")
        #expect(white.moveLine == "Make the first move!")
        #expect(white.lastMove.isEmpty)
        #expect(white.movedPiece(in: variant) == nil)
        #expect(white.check == nil)

        let black = LiveGame(Game(variant), playedAs: .black, against: "Ana")
        #expect(!black.isYourMove)
        #expect(black.headline == "Waiting on Ana…")
        #expect(black.moveLine == "Your opponent moves first")
        #expect(black.isOpponentsMove)
        #expect(!black.spokenSummary.hasPrefix("Ana."), "the headline names them")
        #expect(black.shortStatus == nil, "an hourglass")
    }

    @Test func theLastMoveIsSaidForWhoeverMadeIt() throws {
        let game = try game(mate.prefix(1))
        let black = LiveGame(game, playedAs: .black, against: "Sam")
        #expect(black.moveLine == "Pawn to e5")
        #expect(black.headline == "Your turn!")
        #expect(black.lastMove == [cell("e4").index, cell("e5").index])
        #expect(black.movedPiece(in: variant) == Piece(.white, .pawn))

        let white = LiveGame(game, playedAs: .white, against: "Ana")
        #expect(white.moveLine == "Pawn to e5", "whoever moved, the line is the same")
        #expect(white.headline == "Waiting on Ana…")
    }

    @Test func aCaptureNamesWhatWasTaken() throws {
        let game = try game(mate.prefix(11))
        #expect(LiveGame(game, playedAs: .black, against: "Sam").moveLine == "Bishop took pawn on k7")
        #expect(LiveGame(game, playedAs: .white, against: "Ana").moveLine == "Bishop took pawn on k7")
        #expect(LiveGame(game, playedAs: .white, against: "Ana").captured == "p")
    }

    /// An iMessage bubble says the move from the game itself, in the same words.
    @Test func aGameSaysItsLastMoveAsTheLiveActivityDoes() throws {
        #expect(Game(variant).lastMoveLine == nil)
        for plies in 1...mate.count {
            let game = try game(mate.prefix(plies))
            #expect(game.lastMoveLine == LiveGame(game, playedAs: .white, against: "Sam").moveLine)
        }
    }

    @Test func checkLightsTheKingInCheck() throws {
        // Bxh8+.
        let game = try game(mate.prefix(13))
        let black = LiveGame(game, playedAs: .black, against: "Sam")
        #expect(black.isCheck)
        #expect(black.check == game.position.royalCell(of: .black)?.index)
        #expect(black.spokenSummary.contains("Check!"))
    }

    @Test func theEndSaysWhoWonAndHow() throws {
        let game = try game(mate[...])
        let winner = LiveGame(game, playedAs: .white, against: "Ana")
        #expect(winner.result == .won)
        #expect(winner.headline == "You won!")
        #expect(winner.endingLine == "Checkmate")
        #expect(winner.shortStatus == "You won!")
        #expect(!winner.isYourMove)

        let loser = LiveGame(game, playedAs: .black, against: "Sam")
        #expect(loser.result == .lost)
        #expect(loser.headline == "You lost")
        #expect(loser.check == game.position.royalCell(of: .black)?.index, "the mated king")
        #expect(!loser.isCheck, "the game is over")
    }

    @Test func aDrawSaysHowInItsHeadline() {
        var drawn = LiveGame(Game(variant), playedAs: .white, against: "Sam")
        drawn.result = .drawn
        drawn.ending = Outcome.repetition.methodName
        #expect(drawn.headline == "Draw by Threefold Repetition!")
        #expect(drawn.endingLine == nil)
        #expect(drawn.shortStatus == "½–½")
    }

    /// An end the players made: a game given up, and a draw agreed.
    @Test func aResignationAndAnAgreedDrawAreSaidInWords() throws {
        let resigned = try #require(Game(variant).ended(.resignation(winner: .black))?.game)
        let loser = LiveGame(resigned, playedAs: .white, against: "Sam")
        #expect(loser.headline == "You lost")
        #expect(loser.endingLine == "Resignation")
        #expect(LiveGame(resigned, playedAs: .black, against: "Ana").headline == "You won!")

        let agreed = try #require(Game(variant).ended(.agreement)?.game)
        let drawn = LiveGame(agreed, playedAs: .white, against: "Sam")
        #expect(drawn.headline == "Draw by Agreement!")
        #expect(drawn.shortStatus == "½–½")
    }

    /// ActivityKit refuses a state over 4 KB.
    @Test func itTravelsWellUnderActivityKitsLimit() throws {
        let live = LiveGame(try game(mate.prefix(11)), playedAs: .black, against: String(repeating: "W", count: 40))
        let data = try JSONEncoder().encode(live)
        #expect(data.count < 1024)
        #expect(try JSONDecoder().decode(LiveGame.self, from: data) == live)
    }

    @Test func everyStringIsTranslated() throws {
        let resources = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "HexChessKit/UI/Resources/Localizable.xcstrings")
        let catalog = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: resources)) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: [String: Any]])
        let keys = [
            "Your turn!", "Waiting on %@…", "You won!", "You lost", "Draw by %@!", "Check!",
            "%@ to %@", "%@ took %@ on %@",
            "Make the first move!", "Your opponent moves first",
        ] + [
            Outcome.checkmate(winner: .white), .stalemate(by: .white), .quietMoveLimit, .repetition,
            .resignation(winner: .white), .agreement,
        ].map(\.methodName)
        // English may go without: the key is the English.
        for key in keys {
            let languages = (strings[key]?["localizations"] as? [String: Any])?.keys
            #expect(languages?.filter { $0 != "en" }.count == 33, "\(key)")
        }
    }
}
