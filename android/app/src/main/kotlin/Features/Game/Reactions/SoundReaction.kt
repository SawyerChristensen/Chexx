package com.owlorchard.hexchess

/// A click for each move, a chime for check, and a fanfare or a sigh at the end.
///
/// - Parameters:
///   - sounds: the app's, which outlives the game, so that no player is let go of mid-sound
///     when the game is (`SoundEffects`); nil plays nothing.
///   - settings: where Settings ▸ Sound Effects is kept: on the iPhone the defaults the app shares
///     with its iMessage app, here the app's own.
class SoundReaction(
    private val players: Players,
    private val sounds: SoundEffects?,
    private val settings: UserDefaults = UserDefaults.appGroup,
) : GameReaction {
    /// Read each time, so turning sounds off in the middle of a game takes effect at once.
    /// On by default, as the settings switch shows it.
    private val isOn: Boolean get() = settings.isOn(SharedSetting.soundEffectsEnabled)

    /// A piece put back clicks as a piece put down does.
    override fun tookBack(to: Game) {
        if (isOn) sounds?.play(SoundEffects.Sound.move)
    }

    override fun handle(event: GameEvent, game: Game) {
        if (!isOn) return

        when (event) {
            is GameEvent.moved -> sounds?.play(SoundEffects.Sound.move)
            is GameEvent.check -> sounds?.play(SoundEffects.Sound.check)
            is GameEvent.ended -> {
                // A draw sounds like a loss, as it always has.
                val won = game.variant.winner(of = event.outcome)?.let { players[it] == Players.Player.person } ?: false
                sounds?.play(if (won) SoundEffects.Sound.win else SoundEffects.Sound.loss)
            }
        }
    }
}
