import Foundation
import HexChessCore
import HexChessEngine

/// Who sits at one side of a game, as that side's bar shows them (`PlayerBar`) and the card at
/// the game's end names them (`GameOverCard`).
struct GameSeat: Equatable {
    let side: Side
    var name: String
    /// Their photo. Without one the seat shows its side's king: the CPU, both sides of a game
    /// passed between two people, a stranger from Random Match, and anyone with no photo.
    var photo: PlayerPhoto?
    var isCPU = false
    /// A region code such as "NZ", or empty.
    var country = ""
    /// Their rating, shown online, where the game changes it; nil for a guest.
    var rating: Int?
    /// Someone on another device, who has taken the seat.
    var isOpponentElsewhere = false
    /// Nobody has taken the seat yet: an online game still waiting for its second player.
    var isEmpty = false
}

/// The two seats of a game.
struct GameSeats: Equatable {
    let white: GameSeat
    let black: GameSeat

    subscript(side: Side) -> GameSeat { side == .white ? white : black }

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
                return GameSeat(
                    side: side, name: nearby?.opponentName.flatMap { $0.isEmpty ? nil : $0 } ?? Self.unknown,
                    photo: nearby?.opponentPhoto.map { .jpeg($0) }, isOpponentElsewhere: true)
            case .person:
                // Two people sharing the device are known by their colours.
                guard players.localSides.count == 1 else {
                    return GameSeat(side: side, name: Self.name(of: side))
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
        let photo: PlayerPhoto? = account.profileImageURL.map { .url($0) } ?? account.nearbyPhoto.map { .jpeg($0) }
        return GameSeat(
            side: side, name: name, photo: photo, country: account.country,
            rating: isRated && !account.isGuest ? account.elo : nil)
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
            side: side, name: opponent.displayName, photo: match.isRandomMatch ? nil : opponent.photo,
            country: opponent.country, rating: match.opponentRating, isOpponentElsewhere: true)
    }

    private static var unknown: String { NSLocalizedString("Unknown Player", comment: "") }

    /// "White" or "Black".
    static func name(of side: Side) -> String {
        NSLocalizedString(side == .white ? "white" : "black", comment: "Winner color (white/black)")
    }
}

extension CPULevel {
    /// "Easy", "Medium", "Hard" or "Extra Hard", as the single-player menu's picker names it.
    var localizedName: String {
        switch self {
        case .easy: NSLocalizedString("Easy", comment: "")
        case .hard: NSLocalizedString("Hard", comment: "")
        case .extraHard: NSLocalizedString("Extra Hard", comment: "")
        default: NSLocalizedString("Medium", comment: "")
        }
    }
}
