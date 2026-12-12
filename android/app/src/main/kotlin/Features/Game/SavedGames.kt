package com.owlorchard.hexchess

import android.util.Log
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/// The games in progress the app keeps between launches, one for each mode played on this device.
///
/// The names are the files 1.x wrote on an iPhone, so the two apps keep a game under one name.
enum class SaveSlot(val rawValue: String) {
    singlePlayer("currentSinglePlayer"),
    passAndPlay("currentPassAndPlay");

    val filename: String get() = rawValue

    companion object {
        fun fromRaw(rawValue: String): SaveSlot? = entries.firstOrNull { it.rawValue == rawValue }
    }
}

/// Games in progress, one file each. Reads every format the app has written, and writes the newest
/// over the old file.
///
/// Writes replace the file in one step, so the game there before is gone only once the new one is
/// complete. Writes happen on the calling thread: a file is a few hundred bytes, written once a
/// move, and a later "is there a game to resume?" must see it.
data class SavedGames(val directory: File) {
    fun exists(slot: SaveSlot): Boolean = url(slot).isFile

    /// Nil if there is no game, or it cannot be read.
    ///
    /// - Parameter legacyOpponent: whom a 1.x file was played against, which only its name says.
    fun load(slot: SaveSlot, legacyOpponent: SavedGame.Opponent): SavedGame? = try {
        SavedGame(data = url(slot).readBytes(), legacyOpponent = legacyOpponent)
    } catch (_: Exception) {
        null
    }

    /// The Swift's `save(_:to:)`: `save(game, to = slot)`.
    fun save(game: SavedGame, to: SaveSlot) {
        try {
            directory.mkdirs()
            val file = url(to)
            val written = File(directory, to.filename + ".writing")
            written.writeBytes(game.data())
            try {
                Files.move(
                    written.toPath(), file.toPath(),
                    StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING,
                )
            } catch (_: java.nio.file.AtomicMoveNotSupportedException) {
                Files.move(written.toPath(), file.toPath(), StandardCopyOption.REPLACE_EXISTING)
            }
        } catch (error: Exception) {
            Log.w("SavedGames", "Could not save the game in ${to.filename}: $error")
        }
    }

    fun delete(slot: SaveSlot) {
        url(slot).delete()
    }

    private fun url(slot: SaveSlot): File = File(directory, slot.filename)

    companion object {
        /// The app's own `filesDir/Saves`, where the iPhone has Documents; or under UI test a
        /// folder of its own (`AppEnvironment.documentsDirectory`), so a test run can never read
        /// or overwrite a real player's saves.
        val live: SavedGames
            get() {
                // ANDROID: with no application (a `@Preview`) there are no files of the app's own:
                // a folder among the temporary ones, which nothing else reads.
                val documents = if (Platform.isInstalled) {
                    AppEnvironment.documentsDirectory
                } else {
                    File(System.getProperty("java.io.tmpdir") ?: ".", "HexChess")
                }
                return SavedGames(directory = File(documents, "Saves"))
            }
    }
}
