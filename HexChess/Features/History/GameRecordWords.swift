import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats

/// What the player's history says of a game: whom it was against, how it was played and how it
/// came out for them.
extension GameRecord {
    /// Whom the game was against: the CPU by its level ("Hard CPU"), a person by the name they had then, with
    /// their flag where it is shown here (`HiddenFlags`). Someone in Messages is nobody in
    /// particular: who they are is not kept (`GameRecord.Opponent.messages`). Two people sharing the
    /// device are the game itself, Pass & Play.
    var opponentName: String {
        switch opponent {
        case .passAndPlay:
            NSLocalizedString("Pass & Play", comment: "")
        case .cpu(let level):
            (CPULevel.withID(level) ?? .medium).opponentName
        case .online(let player, _, _), .nearby(let player, _):
            player.name.map(HiddenFlags.here.shown) ?? NSLocalizedString("Unknown Player", comment: "")
        case .messages:
            String(localized: "iMessage opponent")
        }
    }

    /// A friend's id on the server, played online, which the game's link carries. A stranger's from
    /// Random Match was never kept.
    var opponentID: String? {
        if case .online(let player, _, _) = opponent { player.id } else { nil }
    }

    /// `opponentName` says nothing of who it was, so the game's link leaves them their colour:
    /// someone in Messages, or a device that gave no name.
    var isOpponentNameless: Bool {
        switch opponent {
        case .messages, .passAndPlay: true
        case .cpu: false
        case .online(let player, _, _), .nearby(let player, _): player.name == nil
        }
    }

    /// How the game was played, where whom it was against does not say.
    var kind: String? {
        switch opponent {
        case .online(_, _, let isRandomMatch):
            isRandomMatch ? String(localized: "Random Match") : String(localized: "Private Match")
        case .nearby(_, let isSharePlay): isSharePlay ? "SharePlay" : String(localized: "Bluetooth")
        case .passAndPlay, .cpu, .messages: nil
        }
    }

    /// The day it was last played: "Today", "Yesterday", or a date, short, with its year only where
    /// that is not this one.
    var day: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(playedAt) || calendar.isDateInYesterday(playedAt) {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
            formatter.doesRelativeDateFormatting = true
            formatter.formattingContext = .beginningOfSentence
            return formatter.string(from: playedAt)
        }
        let isThisYear = calendar.isDate(playedAt, equalTo: .now, toGranularity: .year)
        let date = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return playedAt.formatted(isThisYear ? date : date.year())
    }

    /// How a game came out for the player.
    enum Result: Equatable {
        case won, lost, drawn, unfinished
        /// Both sides were played here, so nobody here won or lost: the score, White's first, and
        /// how it ended in words.
        case score(String, words: String)
    }

    var result: Result {
        guard let outcome, let variant = Variant.withID(variant) else { return .unfinished }
        let winner = variant.winner(of: outcome)
        guard let side else {
            let score = switch winner {
            case .white: "1–0"
            case .black: "0–1"
            case nil: "½–½"
            }
            return .score(score, words: outcome.resultText(in: variant))
        }
        guard let winner else { return .drawn }
        return winner == side ? .won : .lost
    }
}
