package com.owlorchard.hexchess

/// The home screen's tabs, in the order the tab bar shows them.
enum class HomeTab {
  play, puzzles, learn, profile;

  val id: HomeTab get() = this

  val title: String
    get() = when (this) {
      play -> L("Play")
      puzzles -> L("Puzzles")
      learn -> L("Learn")
      profile -> L("Profile")
    }

  /// The name of the tab's icon, which the tab bar fills in (`HomeTabIcon`): the names the Swift
  /// gives, each standing for one of Material's icons (`Symbols.vector`).
  // ANDROID: the iPhone's Play tab is a crown, which Material does not have: a game controller,
  // as Android's own games show for play.
  val symbol: String
    get() = when (this) {
      play -> "gamecontroller"
      puzzles -> "puzzlepiece"
      learn -> "text.book.closed"
      profile -> "person.crop.circle"
    }

  val accessibilityIdentifier: String
    get() = when (this) {
      play -> A11y.Tab.play
      puzzles -> A11y.Tab.puzzles
      learn -> A11y.Tab.learn
      profile -> A11y.Tab.profile
    }

  companion object {
    val allCases: List<HomeTab> get() = entries
  }
}
