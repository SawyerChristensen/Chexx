package com.owlorchard.hexchess

import androidx.compose.runtime.mutableStateMapOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/// A finished game opened from its link (`SharedGame`), to step through: the game, and who played
/// it. The link is the whole game; no server keeps it. Where it carries a player's id on the Hex
/// Chess server, and the server can be reached, their name and picture are asked for as they are
/// now (`begin()`); until it answers, and with no network, they are known by the name in the link,
/// or else by their colour (`GameSeats(replay)`).
///
/// `GameSetup.replay` shows it in the Play tab as a game that is over, with nothing reacting to it
/// (`ReplayMode`).
///
/// The Swift's initializer fails for a link whose moves are no game, or leave it still going
/// (`SharedGame.game()`): here `GameReplay(shared, profile)` is the companion's `invoke`, and
/// answers nil for one. Two are the same only if they are the one object, as the Swift's
/// `Hashable` has it, which is a Kotlin class's own `equals`.
class GameReplay private constructor(
    val shared: SharedGame,
    /// The game, played again from the link's moves, and over.
    val game: Game,
    private val profile: suspend (String) -> PlayerProfile?,
) {
    private val found = mutableStateMapOf<Side, PlayerProfile>()

    /// The players as the server knows them now, once it has answered.
    val profiles: Map<Side, PlayerProfile> get() = found

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var hasBegun = false

    /// Asks the server who the players are now. Called once, as the game is shown.
    fun begin() {
        if (hasBegun) return
        hasBegun = true
        for (side in Side.entries) {
            val id = shared[side].id ?: continue
            scope.launch {
                val found = profile(id) ?: return@launch
                this@GameReplay.found[side] = found
            }
        }
    }

    companion object {
        /// The Swift's `GameReplay(shared, profile:)`, written the same: `GameReplay(shared) { … }`.
        /// Nil for a link whose moves are no game, or leave it still going (`SharedGame.game()`).
        ///
        /// - Parameter profile: a player as the server knows them, by their id; nil with nobody of
        ///   that id, or no server to ask (`OnlineLobby.profile(of:)`). Called on the main thread.
        operator fun invoke(shared: SharedGame, profile: suspend (String) -> PlayerProfile?): GameReplay? {
            val game = try {
                shared.game()
            } catch (_: Exception) {
                return null
            }
            return GameReplay(shared, game, profile)
        }
    }
}
