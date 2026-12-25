package com.owlorchard.hexchess

/// What UI tests call the controls they drive. Never shown, and never translated.
///
/// Shared by the app and its UI tests, so a renamed identifier is a compile error in the tests
/// rather than a test that silently stops finding its button. On Android each is a control's
/// `Modifier.testTag`. Identifiers rather than labels
/// because every label is translated: a test keyed on "Single Player" fails in Dutch.
object A11y {
  object Menu {
    const val title = "menu.title"
    const val singlePlayer = "menu.singlePlayer"
    const val passAndPlay = "menu.passAndPlay"
    const val online = "menu.online"
    /// The main menu's SharePlay, there only on a FaceTime call.
    const val sharePlay = "menu.sharePlay"
    /// The gear at the right of every tab's top bar.
    const val settings = "menu.settings"
    /// The trophy at the top left of the main menu, which opens the leaderboard.
    const val leaderboard = "menu.leaderboard"
    /// The player's rating in the middle of the top bar, a tap on which opens the leaderboard,
    /// though it is not a button.
    const val rating = "menu.rating"
    const val playAsPicker = "menu.playAsPicker"
    const val newGame = "menu.newGame"
    const val resumeGame = "menu.resumeGame"
    const val levelPicker = "menu.levelPicker"
    const val variantPicker = "menu.variantPicker"
    /// The chevron at the top left of a submenu, one page back; on an iPhone Duo, which moves
    /// it, back to the main menu.
    const val back = "menu.back"
    /// Back in a submenu's last row on an iPhone Duo, one page back (`MenuBackButton`).
    const val pageBack = "menu.pageBack"
  }

  /// The home screen's tab bar.
  object Tab {
    const val play = "tab.play"
    const val puzzles = "tab.puzzles"
    const val learn = "tab.learn"
    const val profile = "tab.profile"
  }

  object Online {
    const val randomMatch = "online.randomMatch"
    /// Host and Join, side by side on the Online page.
    const val host = "online.host"
    const val join = "online.join"
    const val resume = "online.resume"
    /// Host's featured button, before it has made a game.
    const val gameCode = "online.gameCode"
    /// The code of the game Host made, in the page's title.
    const val code = "online.code"
    /// Host's featured button once it has made a game, in Game Code's place: shares the code.
    const val shareCode = "online.shareCode"
    /// Host's iMessage button.
    const val messages = "online.messages"
    /// Opens the game Host made before anyone has joined it.
    const val start = "online.start"
    /// Join's featured button, before a code is typed.
    const val enterCode = "online.enterCode"
    /// Where a code is typed: the slots on Join's featured button.
    const val codeSlots = "online.codeSlots"
    const val codeField = "online.codeField"
    /// Joins the game whose code was typed.
    const val confirmJoin = "online.confirmJoin"
    const val bluetooth = "online.bluetooth"
    /// Join's featured button while it looks for a player nearby.
    const val nearbyStatus = "online.nearbyStatus"
    /// The opponent's name and photo above the board.
    const val opponent = "online.opponent"
  }

  object SharePlay {
    /// The SharePlay page's featured button, saying what it is waiting for.
    const val status = "sharePlay.status"
  }

  object Game {
    /// The board as a whole. Its tiles are `Board.tile(_:)`.
    const val board = "game.board"
    const val back = "game.back"
    const val moveHistory = "game.moveHistory"
    /// What the bar of the side to move says at its right: your turn, thinking, check; and
    /// once the game is over, each side's score.
    const val status = "game.status"
    /// A player's bar, over or under the board, by the side it is for.
    const val whiteBar = "game.playerBar.white"
    const val blackBar = "game.playerBar.black"
    fun playerBar(side: Side): String = if (side == Side.white) whiteBar else blackBar
    /// Under the board: to the start, a move back, a move on, and to the newest move.
    const val firstMove = "game.firstMove"
    const val previousMove = "game.previousMove"
    const val nextMove = "game.nextMove"
    const val newestMove = "game.newestMove"
    /// Beside those, against the CPU and in pass and play: the arrow that takes a move back.
    const val undo = "game.undo"
    /// Against someone on another device: the flag that gives the game up, and the ½ that
    /// offers a draw, or answers the one offered.
    const val resign = "game.resign"
    const val draw = "game.draw"
    /// The two buttons that take the row's place to ask "sure?": the one that goes through
    /// with it, and Cancel. For a draw the opponent offered, Accept and Decline.
    const val confirmResign = "game.confirmResign"
    const val confirmDraw = "game.confirmDraw"
    const val acceptDraw = "game.acceptDraw"
    const val declineDraw = "game.declineDraw"
    const val cancel = "game.cancel"
    /// In their place once the game is over: brings its card back over the board.
    const val showResult = "game.showResult"
  }

  object Puzzle {
    /// The board as a whole. Its tiles are `Board.tile(_:)`.
    const val board = "puzzle.board"
    /// Under the board: right, wrong or solved.
    const val status = "puzzle.status"
    /// Over the board: what to find, "Mate in 3", counted down as the moves are made.
    const val goal = "puzzle.goal"
    /// Left of Show Next Move: the piece to move wiggles, and nothing moves.
    const val hint = "puzzle.hint"
    /// Makes the solver's next move for the player.
    const val showNextMove = "puzzle.showNextMove"
    /// The flame at the top of the tab, with the days in a row solved.
    const val streak = "puzzle.streak"
    /// Once the puzzle is done: turns on a reminder each morning.
    const val remindMe = "puzzle.remindMe"
  }

  /// The iMessage app's window.
  object Messages {
    /// Start Game, and with a game on the table New Game.
    const val start = "messages.start"
    /// With a game on the table: the way to its board, at the window's full height.
    const val openBoard = "messages.openBoard"
    const val wins = "messages.wins"
    /// After Start Game: that the invitation is the person's to send.
    const val hint = "messages.hint"
    const val settings = "messages.settings"
  }

  object GameOver {
    const val viewBoard = "gameOver.viewBoard"
    const val rematch = "gameOver.rematch"
    /// Out of the game, back to the menu page it was started from.
    const val newGame = "gameOver.newGame"
    /// At the card's top corner: the game as text, to the share sheet.
    const val share = "gameOver.share"
    /// The line that says who won and how.
    const val result = "gameOver.result"
  }

  object Board {
    const val board = "board"
    /// For example "tile.f5".
    fun tile(name: String): String = "tile.$name"
    /// For example "promotion.queen".
    fun promotion(kindName: String): String = "promotion.$kindName"
  }

  object Leaderboard {
    const val close = "leaderboard.close"
    /// The player's own place, pinned along the bottom while their row is out of sight.
    const val ownPlace = "leaderboard.ownPlace"
    /// The player's own row in the list.
    const val ownRow = "leaderboard.ownRow"
    /// Anyone else's row in the list, by place: 4 and down.
    fun row(rank: Int): String = "leaderboard.row.$rank"
  }

  object Profile {
    /// A Game Center player's picture, which opens their profile in Game Center.
    const val picture = "profile.picture"
    const val name = "profile.name"
    /// The pencil beside the name, which only a player without Game Center has.
    const val editName = "profile.editName"
    const val rating = "profile.rating"
    const val country = "profile.country"
    /// Signing out and deleting the account, which only a player without Game Center has.
    const val signOut = "profile.signOut"
    const val deleteAccount = "profile.deleteAccount"
    /// A guest's way in: Game Center.
    const val gameCenterSignIn = "profile.gameCenterSignIn"
    /// A Game Center player's button at the top left, which opens Game Center over the app.
    const val gameCenter = "profile.gameCenter"
    /// The guest's small link that unfolds Apple and Google, for a 1.x account.
    const val returningSignIn = "profile.returningSignIn"
    /// An achievement's row, by its local id, such as "hex_machina".
    fun achievement(id: String): String = "profile.achievement.$id"
  }

  /// The Learn tab: the rules, as a book.
  object Learn {
    /// A page of the rules, by its number from 1.
    fun page(number: Int): String = "learn.page.$number"
    /// The table of contents at the top bar's right.
    const val contents = "learn.contents"
    /// A line of the table of contents, by the number of the page it turns to.
    fun entry(number: Int): String = "learn.entry.$number"
    /// The way back a page and the way on: at the foot of the book, and on the Mac in the
    /// window's toolbar.
    const val previousPage = "learn.previousPage"
    const val nextPage = "learn.nextPage"
  }

  object Settings {
    const val highlightToggle = "settings.highlight"
    const val lowMotionToggle = "settings.lowMotion"
    const val coordinatesToggle = "settings.coordinates"
    const val soundEffectsToggle = "settings.soundEffects"
    const val backgroundMusicToggle = "settings.backgroundMusic"
    const val turnNotificationToggle = "settings.turnNotification"
    const val puzzleReminderToggle = "settings.puzzleReminder"
    /// The row of theme swatches, and each swatch by its `AppTheme` id ("green").
    const val themePicker = "settings.theme"
    fun theme(id: String): String = "settings.theme.$id"
    /// The sheet's close button, on iPhone and iPad. The Mac's settings are a window of their own.
    const val close = "settings.close"
  }
}
