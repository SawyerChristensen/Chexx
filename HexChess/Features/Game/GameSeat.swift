import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats

/// Who sits at one side of a game, as that side's bar shows them (`PlayerBar`) and the card at
/// the game's end names them (`GameOverCard`).
struct GameSeat: Equatable {
    let side: Side
    /// Their name, ending in their flag where they have one (`Country.name`).
    var name: String
    /// Their photo. Without one the seat shows its side's king: the CPU, both sides of a game
    /// passed between two people, a stranger from Random Match, and anyone with no photo.
    var photo: PlayerPhoto?
    var isCPU = false
    /// Their rating, shown online, where the game changes it; nil for a guest.
    var rating: Int?
    /// Their id on the server, which the game's link carries so that whoever opens it sees their
    /// name and picture (`SharedGame`); nil for the CPU, two people sharing the device, someone
    /// nearby, and a stranger from Random Match, whose photo is not shown.
    var playerID: String?
    /// Someone on another device, who has taken the seat.
    var isOpponentElsewhere = false
    /// Nobody has taken the seat yet: an online game still waiting for its second player.
    var isEmpty = false
    /// Known here only by their colour, or as "You": a name that says nothing to anyone who was
    /// not at the board, so the game written out leaves it unsaid (`GameTranscript`).
    var isNameless = false
}

/// The two seats of a game.
struct GameSeats: Equatable {
    let white: GameSeat
    let black: GameSeat

    subscript(side: Side) -> GameSeat { side == .white ? white : black }

    init(white: GameSeat, black: GameSeat) {
        self.white = white
        self.black = black
    }

    /// Who plays `controller`'s game: the player on this device from `account`, an online
    /// opponent from `match`, someone nearby from `nearby`.
    @MainActor
    init(controller: GameController, match: OnlineMatch?, nearby: NearbyMatch?, account: Account) {
        func seat(_ side: Side) -> GameSeat {
            let players = controller.mode.players
            switch players[side] {
            case .cpu:
                let level = (controller.mode as? CPUMode)?.level ?? .medium
                return GameSeat(side: side, name: level.localizedName, isCPU: true)
            case .remote:
                if let match { return Self.opponent(in: match, side: side) }
                // Their device put their flag on the name; one hidden here is taken off (`HiddenFlags`).
                return GameSeat(
                    side: side,
                    name: nearby?.opponentName.flatMap { $0.isEmpty ? nil : HiddenFlags.here.shown($0) } ?? Self.unknown,
                    photo: nearby?.opponentPhoto.map { .jpeg($0) }, isOpponentElsewhere: true)
            case .person:
                // Two people sharing the device are known by their colours.
                guard players.localSides.count == 1 else {
                    return GameSeat(side: side, name: Self.name(of: side), isNameless: true)
                }
                return Self.player(account, side: side, isRated: match != nil)
            }
        }
        white = seat(.white)
        black = seat(.black)
    }

    /// The player on this device. Their rating only online, where it is at stake.
    @MainActor
    private static func player(_ account: Account, side: Side, isRated: Bool) -> GameSeat {
        let name = account.displayName.isEmpty ? NSLocalizedString("You", comment: "") : account.displayName
        return GameSeat(
            side: side, name: Country.name(name, withFlagOf: account.country), photo: account.picture,
            rating: isRated && !account.isGuest ? account.elo : nil, playerID: account.playerID,
            isNameless: account.displayName.isEmpty)
    }

    /// The online opponent: until someone joins, an empty seat; a stranger's photo is not shown.
    @MainActor
    private static func opponent(in match: OnlineMatch, side: Side) -> GameSeat {
        guard let opponent = match.opponent else {
            return GameSeat(
                side: side, name: NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage"),
                isEmpty: true)
        }
        return GameSeat(
            side: side, name: Country.name(opponent.displayName, withFlagOf: opponent.country),
            photo: match.isRandomMatch ? nil : opponent.photo, rating: match.opponentRating,
            playerID: match.isRandomMatch ? nil : match.opponentID, isOpponentElsewhere: true)
    }

    /// Who played a game opened from its link (`GameReplay`): as the server knows them now, where
    /// the link has their id and the server has answered; else by the name in the link; else by
    /// their colour.
    @MainActor
    init(replay: GameReplay) {
        func seat(_ side: Side) -> GameSeat {
            let player = replay.shared[side]
            let profile = replay.profiles[side]
            // The link's name ends in the flag it had when the game was shared (`transcriptName`),
            // taken off where it is hidden here (`HiddenFlags`).
            let name = profile?.name.map { Country.name($0, withFlagOf: profile?.country ?? "") }
                ?? player.name.map(HiddenFlags.here.shown)
            return GameSeat(
                side: side, name: name ?? Self.name(of: side), photo: profile?.photo,
                playerID: player.id, isNameless: name == nil)
        }
        white = seat(.white)
        black = seat(.black)
    }

    /// Who played a game from the player's history (`GameReview`): the player as they are now, on the
    /// side they had, and whoever it was against as the history names them, with their photo where
    /// the server knows them.
    @MainActor
    init(review: GameReview, account: Account) {
        let record = review.record
        func seat(_ side: Side) -> GameSeat {
            guard let own = record.side else {
                return GameSeat(side: side, name: Self.name(of: side), isNameless: true)
            }
            if side == own { return Self.player(account, side: side, isRated: false) }
            return GameSeat(
                side: side, name: record.opponentName, photo: review.opponentPhoto, playerID: record.opponentID,
                isNameless: record.isOpponentNameless)
        }
        white = seat(.white)
        black = seat(.black)
    }

    private static var unknown: String { NSLocalizedString("Unknown Player", comment: "") }

    /// "White" or "Black".
    static func name(of side: Side) -> String {
        NSLocalizedString(side == .white ? "white" : "black", comment: "Winner color (white/black)")
    }
}

extension CPULevel {
    /// "Easy", "Medium", "Hard" or "Brutal", as the single-player menu's picker names it.
    var localizedName: String {
        switch self {
        case .easy: NSLocalizedString("Easy", comment: "")
        case .hard: NSLocalizedString("Hard", comment: "")
        case .extraHard: NSLocalizedString("Brutal", comment: "")
        default: NSLocalizedString("Medium", comment: "")
        }
    }

    /// "Hard CPU": its name where a past game says whom it was against, with no chip before it
    /// (Sawyer, December 2026). A string for each level, since in most languages the word for the
    /// level changes beside the word for the CPU.
    var opponentName: String {
        switch self {
        case .easy: String(localized: "Easy CPU")
        case .hard: String(localized: "Hard CPU")
        case .extraHard: String(localized: "Brutal CPU")
        default: String(localized: "Medium CPU")
        }
    }
}
