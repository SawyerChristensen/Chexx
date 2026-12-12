package com.owlorchard.hexchess

/// How a game screen begins: which mode, and whether it carries on the game kept for that mode.
///
/// `resume` carries on the saved game if there is one, in the variant it began in. Otherwise any
/// saved game is thrown away, as starting a new game always has, and the new one is in the variant
/// chosen in the menu.
sealed interface GameSetup {
    data class passAndPlay(val resume: Boolean) : GameSetup

    /// Against the CPU, with the side and level last chosen in the menu. A resumed game keeps the
    /// side and level it began with; a 1.x game, which recorded no level, takes the chosen one.
    data class cpu(val resume: Boolean) : GameSetup

    /// Against someone on another device, from the moves the server has.
    data class online(val match: OnlineMatch) : GameSetup

    /// Against someone on a device nearby, over Bluetooth, in the variant the two agreed.
    data class nearby(val match: NearbyMatch) : GameSetup

    /// A finished game opened from its link, to step through. Nobody plays it, and nothing reacts
    /// to it: no file, no achievement, no win counted, no sound.
    data class replay(val replay: GameReplay) : GameSetup

    /// The game to show, with everything that reacts to it.
    fun makeController(
        services: GameServices,
        saves: SavedGames = SavedGames.live,
        defaults: UserDefaults = UserDefaults.standard,
    ): GameController = makeController(
        services = services, saves = saves,
        chosen = MenuChoices(string = { defaults.string(forKey = it) }, variant = { VariantPicker.chosen(defaults) }),
    )

    /// The same, with the menu's choices read through `chosen`: for where there is no
    /// `UserDefaults` to read them from, which needs the phone (a unit test on the Mac's JVM).
    fun makeController(services: GameServices, saves: SavedGames, chosen: MenuChoices): GameController =
        when (this) {
            is passAndPlay -> {
                val saved = if (resume) saves.load(SaveSlot.passAndPlay, legacyOpponent = SavedGame.Opponent.passAndPlay) else null
                val opening = GameOpening(saved, chosen)
                start(PassAndPlayMode(), opening, saved, services, saves)
            }

            is cpu -> {
                var person = if (chosen.string(SettingsKey.singlePlayerHumanColor.name) == "black") Side.black else Side.white
                var level = chosen.string(SettingsKey.cpuLevel.name)?.let { CPULevel.withID(it) } ?: CPULevel.medium
                val saved = if (resume) {
                    saves.load(
                        SaveSlot.singlePlayer,
                        legacyOpponent = SavedGame.Opponent.cpu(side = person.opponent, level = level.id),
                    )
                } else {
                    null
                }
                val opponent = saved?.opponent
                if (opponent is SavedGame.Opponent.cpu) {
                    person = opponent.side.opponent
                    level = CPULevel.withID(opponent.level) ?: level
                }
                val opening = GameOpening(saved, chosen)
                val mode = CPUMode(person = person, level = level, variant = opening.game.variant)
                start(mode, opening, saved, services, saves)
            }

            is online -> {
                val mode = OnlineMode(match = match)
                val game = match.startingGame
                // ANDROID: no `LiveActivityReaction`: there is no Live Activity.
                val reactions = GameReactions.all(
                    mode, rulesRevision = OnlineMatch.variant.rulesRevision, services = services, saves = saves,
                ) + listOf(OnlineReaction(match = match, players = mode.players))
                match.begin()
                GameController(game = game, mode = mode, reactions = reactions)
            }

            is nearby -> {
                val mode = NearbyMode(match = match)
                val game = try {
                    Game(match.variant, trusting = match.moves)
                } catch (_: Exception) {
                    Game(match.variant)
                }
                val reactions = GameReactions.all(
                    mode, rulesRevision = match.variant.rulesRevision, services = services, saves = saves,
                ) + listOf(NearbyReaction(match = match, players = mode.players, achievements = services.achievements))
                GameController(game = game, mode = mode, reactions = reactions)
            }

            is replay -> {
                this.replay.begin()
                GameController(game = this.replay.game, mode = ReplayMode(), reactions = emptyList())
            }
        }

    /// What `makeController` reads of the menu's remembered choices: a `UserDefaults`' strings by
    /// their keys, and the variant a new game is played in (`VariantPicker.chosen`).
    class MenuChoices(val string: (String) -> String?, val variant: () -> Variant = { Variant.glinski })
}

/// The game a screen opens on: the saved one if it can be read, or a new one.
private class GameOpening(saved: SavedGame?, chosen: GameSetup.MenuChoices) {
    val game: Game
    val rulesRevision: Int

    init {
        val resumed = try {
            saved?.game()
        } catch (_: Exception) {
            null
        }
        if (saved != null && resumed != null) {
            game = resumed
            rulesRevision = saved.rulesRevision
        } else {
            val variant = chosen.variant()
            game = Game(variant)
            rulesRevision = variant.rulesRevision
        }
    }
}

private fun start(
    mode: GameMode, opening: GameOpening, saved: SavedGame?, services: GameServices, saves: SavedGames,
): GameController {
    // A new game replaces the old. A finished one, which a 1.x save may turn out to be under
    // 2.0's draw rules, is shown but not offered again.
    val slot = mode.saveSlot
    if (slot != null && (saved == null || opening.game.outcome != null)) {
        saves.delete(slot)
    }
    val reactions = GameReactions.all(
        mode, rulesRevision = opening.rulesRevision, services = services, saves = saves,
    )
    return GameController(game = opening.game, mode = mode, reactions = reactions)
}
