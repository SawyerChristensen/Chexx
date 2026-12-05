import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats

/// How a game screen begins: which mode, and whether it carries on the game kept for that mode.
///
/// `resume` carries on the saved game if there is one, in the variant it began in. Otherwise any
/// saved game is thrown away, as starting a new game always has, and the new one is in the variant
/// chosen in the menu.
enum GameSetup: Hashable {
    case passAndPlay(resume: Bool)
    /// Against the CPU, with the side and level last chosen in the menu. A resumed game keeps the
    /// side and level it began with; a 1.x game, which recorded no level, takes the chosen one.
    case cpu(resume: Bool)
    /// Against someone on another device, from the moves the server has.
    case online(OnlineMatch)
    /// Against someone on a device nearby, over Bluetooth, in the variant the two agreed.
    case nearby(NearbyMatch)

    /// The game to show, with everything that reacts to it.
    @MainActor
    func makeController(
        services: GameServices, saves: SavedGames = .live, defaults: UserDefaults = .standard
    ) -> GameController {
        switch self {
        case .passAndPlay(let resume):
            let saved = resume ? saves.load(.passAndPlay, legacyOpponent: .passAndPlay) : nil
            let opening = Opening(saved, defaults)
            return start(PassAndPlayMode(), opening, saved, services, saves, defaults)

        case .cpu(let resume):
            var person: Side = defaults.string(forKey: SettingsKey.singlePlayerHumanColor.name) == "black"
                ? .black : .white
            var level = defaults.string(forKey: SettingsKey.cpuLevel.name).flatMap(CPULevel.withID) ?? .medium
            let saved = resume
                ? saves.load(.singlePlayer, legacyOpponent: .cpu(side: person.opponent, level: level.id)) : nil
            if case .cpu(let side, let id)? = saved?.opponent {
                person = side.opponent
                level = CPULevel.withID(id) ?? level
            }
            let opening = Opening(saved, defaults)
            let mode = CPUMode(person: person, level: level, variant: opening.game.variant)
            return start(mode, opening, saved, services, saves, defaults)

        case .online(let match):
            let mode = OnlineMode(match: match)
            // Trusted, since the opponent may be on 1.x. Only a move from the wrong side is refused,
            // which no real game has.
            let game = (try? Game(OnlineMatch.variant, trusting: match.startingMoves)) ?? Game(OnlineMatch.variant)
            let reactions = GameReactions.all(
                for: mode, rulesRevision: OnlineMatch.variant.rulesRevision, services: services, saves: saves,
                defaults: defaults)
                + [OnlineReaction(match: match, players: mode.players),
                   LiveActivityReaction(match: match, players: mode.players, activity: match.liveActivity)]
            match.begin()
            return GameController(game: game, mode: mode, reactions: reactions)

        case .nearby(let match):
            let mode = NearbyMode(match: match)
            let game = (try? Game(match.variant, trusting: match.moves)) ?? Game(match.variant)
            let reactions = GameReactions.all(
                for: mode, rulesRevision: match.variant.rulesRevision, services: services, saves: saves,
                defaults: defaults)
                + [NearbyReaction(match: match, players: mode.players)]
            return GameController(game: game, mode: mode, reactions: reactions)
        }
    }

    /// The game a screen opens on: the saved one if it can be read, or a new one.
    private struct Opening {
        let game: Game
        let rulesRevision: Int

        init(_ saved: SavedGame?, _ defaults: UserDefaults) {
            if let saved, let resumed = try? saved.game() {
                game = resumed
                rulesRevision = saved.rulesRevision
            } else {
                let variant = VariantPicker.chosen(in: defaults)
                game = Game(variant)
                rulesRevision = variant.rulesRevision
            }
        }
    }

    @MainActor
    private func start(
        _ mode: any GameMode, _ opening: Opening, _ saved: SavedGame?, _ services: GameServices,
        _ saves: SavedGames, _ defaults: UserDefaults
    ) -> GameController {
        // A new game replaces the old. A finished one, which a 1.x save may turn out to be under
        // 2.0's draw rules, is shown but not offered again.
        if let slot = mode.saveSlot, saved == nil || opening.game.outcome != nil {
            saves.delete(slot)
        }
        let reactions = GameReactions.all(
            for: mode, rulesRevision: opening.rulesRevision, services: services, saves: saves,
            defaults: defaults)
        return GameController(game: opening.game, mode: mode, reactions: reactions)
    }
}
