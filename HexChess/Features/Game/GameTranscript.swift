import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI

/// A finished game in words: the app's name and the variant's, who played, how it ended, and the
/// moves as the bar over the board writes them, numbered in pairs with the score after them, as a
/// chess game is written down. Then, on a line of its own, the link that opens the game in Hex
/// Chess to step through (`SharedGame`).
///
///     Hex Chess · Gliński
///     White: Sam (1512)
///     Black: Ada (1498)
///     Sam wins by Checkmate!
///
///     1. e5 Ng9 2. Nf4 Rh8 3. Nxi7# 1–0
///
///     https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=…&b=Ada&bi=…&m=5Wt4uc…
///
/// The words are for people to read. Nothing reads them back, and nothing could: the notation is
/// 1.x's, which does not tell apart two pieces able to reach the same tile (`MoveRecord`). The
/// link is what the app reads: every move exactly, and who played.
///
/// The game-over card's Share sends the link alone (`GameShare`), and takes its mail's subject
/// from `title`: in a message the link shows the finished board, and beside that the game written
/// out was too much to read (Sawyer, December 2026). So `text` is sent nowhere now.
struct GameTranscript: Equatable {
    /// The app's name and the variant's.
    let title: String
    /// White's line and then Black's, each only for a seat with a name of its own.
    let players: [String]
    /// For example "Sam wins by Checkmate!".
    let result: String
    /// Every move in notation, White's first.
    let moves: [String]
    /// Nil for a draw.
    let winner: Side?
    /// Opens the game in Hex Chess, to step through. Nil for a game no link carries: one longer
    /// than any is (`SharedGame.longestGame`).
    let link: URL?

    /// The game written out in full.
    var text: String {
        ([title] + players + [result, "", movetext] + (link.map { ["", $0.absoluteString] } ?? []))
            .joined(separator: "\n")
    }

    /// "1. e5 Ng9 2. Nf4 1–0": the moves in pairs, each pair numbered, then the score.
    var movetext: String {
        let pairs = stride(from: 0, to: moves.count, by: 2).map { first in
            "\(first / 2 + 1). " + moves[first..<min(first + 2, moves.count)].joined(separator: " ")
        }
        return (pairs + [score]).joined(separator: " ")
    }

    /// White's score, then Black's.
    private var score: String {
        switch winner {
        case .white: "1–0"
        case .black: "0–1"
        case nil: "½–½"
        }
    }
}

extension GameTranscript {
    /// `game`, which is over, as its card names its players and says how it ended.
    init(_ game: Game, seats: GameSeats, result: String) {
        title = NSLocalizedString("Hex Chess", comment: "") + " · " + game.variant.localizedName
        players = [seats.white, seats.black].compactMap(\.transcriptLine)
        self.result = result
        moves = game.records.map(\.notation)
        winner = game.outcome.flatMap(game.variant.winner(of:))
        link = SharedGame(game, white: seats.white.shared, black: seats.black.shared).flatMap { try? $0.url() }
    }
}

extension GameSeat {
    /// "White: Sam (1512)", or "Black: CPU (Hard)". Nil for a seat nobody elsewhere would know by
    /// its name: the text is read by someone who was not at the board.
    fileprivate var transcriptLine: String? {
        guard let transcriptName else { return nil }
        var line = GameSeats.name(of: side) + ": " + transcriptName
        if let rating { line += " (\(rating))" }
        return line
    }

    /// "Sam", or "CPU (Hard)"; nil for a seat known only by its colour, or as "You".
    private var transcriptName: String? {
        guard !isNameless, !isEmpty else { return nil }
        return isCPU ? "CPU (\(name))" : name
    }

    /// Who sat here, as the game's link says it: by the same name, and by their id on the server.
    fileprivate var shared: SharedGame.Player {
        SharedGame.Player(name: transcriptName, id: playerID)
    }
}
