package com.owlorchard.hexchess

/// Why saved or received data could not be read.
///
/// The Swift's enum is an exception here, its cases by their Swift names: thrown, caught as
/// `FormatError`, and compared (`FormatError.unknownVariant("shogi")`) as the Swift's are.
sealed class FormatError(message: String) : Exception(message) {
  data object notASavedGame : FormatError("notASavedGame") {
    private fun readResolve(): Any = notASavedGame
  }

  /// Written by a newer version of the app.
  data class newerFormat(val format: Int) : FormatError("newerFormat($format)")

  data class unknownVariant(val id: String) : FormatError("unknownVariant($id)")

  data class unreadableMove(val text: String) : FormatError("unreadableMove($text)")

  data object notAPuzzleFile : FormatError("notAPuzzleFile") {
    private fun readResolve(): Any = notAPuzzleFile
  }

  /// Not a finished game's link (`SharedGame`), or not a whole one.
  data object notASharedGame : FormatError("notASharedGame") {
    private fun readResolve(): Any = notASharedGame
  }

  /// A shared game's moves leave it still going: its link was cut short.
  data object unfinishedGame : FormatError("unfinishedGame") {
    private fun readResolve(): Any = unfinishedGame
  }
}
