package com.owlorchard.hexchess

/// The model half of the Swift's `PlayerNote.swift`: what a game says of a player, at the right of
/// their bar. The view is `PlayerNoteView.kt`'s `@Composable fun PlayerNote(kind, turn, later)`,
/// which may share this object's name: a Kotlin function cannot hold the Swift view's nested
/// types, so they are here, as `PlayerNote.Kind` and `PlayerNote.Ending`.
object PlayerNote {
    sealed interface Kind {
        data object none : Kind

        /// To move, on this device.
        data object yourTurn : Kind

        /// To move, and it is the CPU, which thinks.
        data object thinking : Kind

        /// To move, on another device: someone online or nearby, whose move this device waits
        /// for. They are not said to be thinking: they may have put the phone down (Sawyer,
        /// December 2026).
        data object waiting : Kind

        /// To move, and in check.
        data object check : Kind

        /// Someone nearby, who has gone.
        data object left : Kind

        /// They have offered a draw, which waits for the other player's answer.
        data object drawOffered : Kind

        /// The game is over: "1", "½" or "0", and before it how the players ended it, if they
        /// did and the board did not.
        data class score(val score: String, val won: Boolean, val how: Ending? = null) : Kind
    }

    /// How a player ended a game away from the board.
    enum class Ending {
        /// They gave it up.
        resigned,

        /// They agreed a draw with the other.
        drawAgreed;

        /// The Swift's is a `Text`; here its words, in the player's language.
        val words: String
            get() = when (this) {
                resigned -> L("Resigned")
                drawAgreed -> L("Draw agreed")
            }
    }
}
