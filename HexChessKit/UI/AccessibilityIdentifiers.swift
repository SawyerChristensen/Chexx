import HexChessCore

/// What UI tests call the controls they drive. Never shown, and never translated.
///
/// Shared by the app and its UI tests, so a renamed identifier is a compile error in the tests
/// rather than a test that silently stops finding its button. Identifiers rather than labels
/// because every label is translated: a test keyed on "Single Player" fails in Dutch.
public enum A11y {
    public enum Menu {
        public static let title = "menu.title"
        public static let singlePlayer = "menu.singlePlayer"
        public static let passAndPlay = "menu.passAndPlay"
        public static let online = "menu.online"
        /// The main menu's SharePlay, there only on a FaceTime call.
        public static let sharePlay = "menu.sharePlay"
        /// The gear at the right of every tab's top bar.
        public static let settings = "menu.settings"
        /// The trophy at the top left of the main menu, which opens the leaderboard.
        public static let leaderboard = "menu.leaderboard"
        /// The player's rating in the middle of the top bar, a tap on which opens the leaderboard,
        /// though it is not a button.
        public static let rating = "menu.rating"
        public static let playAsPicker = "menu.playAsPicker"
        public static let newGame = "menu.newGame"
        public static let resumeGame = "menu.resumeGame"
        public static let levelPicker = "menu.levelPicker"
        public static let variantPicker = "menu.variantPicker"
        /// The chevron at the top left of a submenu, one page back; on an iPhone Duo, which moves
        /// it, back to the main menu.
        public static let back = "menu.back"
        /// Back in a submenu's last row on an iPhone Duo, one page back (`MenuBackButton`).
        public static let pageBack = "menu.pageBack"
    }

    /// The home screen's tab bar.
    public enum Tab {
        public static let play = "tab.play"
        public static let puzzles = "tab.puzzles"
        public static let learn = "tab.learn"
        public static let profile = "tab.profile"
    }

    public enum Online {
        public static let randomMatch = "online.randomMatch"
        /// On Random Match's sheet: how many play and how long it takes, or that it may take a while;
        /// the ways to play at once; and Cancel.
        public static let searchOutlook = "online.search.outlook"
        public static let searchSinglePlayer = "online.search.singlePlayer"
        public static let searchHost = "online.search.host"
        public static let searchCancel = "online.search.cancel"
        /// Host and Join, side by side on the Online page.
        public static let host = "online.host"
        public static let join = "online.join"
        public static let resume = "online.resume"
        /// Host's featured button, before it has made a game.
        public static let gameCode = "online.gameCode"
        /// The code of the game Host made, in the page's title.
        public static let code = "online.code"
        /// Host's featured button once it has made a game, in Get Game Code's place: shares the code.
        public static let shareCode = "online.shareCode"
        /// Host's iMessage button.
        public static let messages = "online.messages"
        /// Opens the game Host made before anyone has joined it.
        public static let start = "online.start"
        /// Join's featured button, before a code is typed.
        public static let enterCode = "online.enterCode"
        /// Where a code is typed: the slots on Join's featured button.
        public static let codeSlots = "online.codeSlots"
        public static let codeField = "online.codeField"
        /// Joins the game whose code was typed.
        public static let confirmJoin = "online.confirmJoin"
        public static let bluetooth = "online.bluetooth"
        /// Join's featured button while it looks for a player nearby.
        public static let nearbyStatus = "online.nearbyStatus"
        /// The opponent's name and photo above the board.
        public static let opponent = "online.opponent"
    }

    public enum SharePlay {
        /// The SharePlay page's featured button, saying what it is waiting for.
        public static let status = "sharePlay.status"
    }

    public enum Game {
        /// The board as a whole. Its tiles are `Board.tile(_:)`.
        public static let board = "game.board"
        public static let back = "game.back"
        public static let moveHistory = "game.moveHistory"
        /// What the bar of the side to move says at its right: your turn, thinking, check; and
        /// once the game is over, each side's score.
        public static let status = "game.status"
        /// A player's bar, over or under the board, by the side it is for.
        public static let whiteBar = "game.playerBar.white"
        public static let blackBar = "game.playerBar.black"
        public static func playerBar(_ side: Side) -> String { side == .white ? whiteBar : blackBar }
        /// Under the board: to the start, a move back, a move on, and to the newest move.
        public static let firstMove = "game.firstMove"
        public static let previousMove = "game.previousMove"
        public static let nextMove = "game.nextMove"
        public static let newestMove = "game.newestMove"
        /// Beside those, against the CPU and in pass and play: the arrow that takes a move back.
        public static let undo = "game.undo"
        /// Against someone on another device: the flag that gives the game up, and the ½ that
        /// offers a draw, or answers the one offered.
        public static let resign = "game.resign"
        public static let draw = "game.draw"
        /// The two buttons that take the row's place to ask "sure?": the one that goes through
        /// with it, and Cancel. For a draw the opponent offered, Accept and Decline.
        public static let confirmResign = "game.confirmResign"
        public static let confirmDraw = "game.confirmDraw"
        public static let acceptDraw = "game.acceptDraw"
        public static let declineDraw = "game.declineDraw"
        public static let cancel = "game.cancel"
        /// In their place once the game is over: brings its card back over the board.
        public static let showResult = "game.showResult"
        /// There in a finished game from the player's history: its link, to the share sheet.
        public static let share = "game.share"
    }

    public enum Puzzle {
        /// The board as a whole. Its tiles are `Board.tile(_:)`.
        public static let board = "puzzle.board"
        /// Under the board: right, wrong or solved.
        public static let status = "puzzle.status"
        /// Over the board: what to find, "Mate in 3", counted down as the moves are made.
        public static let goal = "puzzle.goal"
        /// First under the board: takes back the solver's last move and the reply to it.
        public static let undo = "puzzle.undo"
        /// Between the arrow and Next Move: the piece to move wiggles, and nothing moves.
        public static let hint = "puzzle.hint"
        /// Makes the solver's next move for the player.
        public static let nextMove = "puzzle.nextMove"
        /// The flame at the top of the tab, with the days in a row solved.
        public static let streak = "puzzle.streak"
        /// Once the puzzle is done: turns on a reminder each morning.
        public static let remindMe = "puzzle.remindMe"
    }

    /// The iMessage app's window.
    public enum Messages {
        /// Start Game, and with a game on the table New Game.
        public static let start = "messages.start"
        /// With a game on the table: the way to its board, at the window's full height.
        public static let openBoard = "messages.openBoard"
        public static let wins = "messages.wins"
        /// After Start Game: that the invitation is the person's to send.
        public static let hint = "messages.hint"
        public static let settings = "messages.settings"
    }

    public enum GameOver {
        public static let viewBoard = "gameOver.viewBoard"
        public static let rematch = "gameOver.rematch"
        /// Out of the game, back to the menu page it was started from.
        public static let newGame = "gameOver.newGame"
        /// At the card's top corner: the game as text, to the share sheet.
        public static let share = "gameOver.share"
        /// The line that says who won and how.
        public static let result = "gameOver.result"
    }

    public enum Board {
        public static let board = "board"
        /// For example "tile.f5".
        public static func tile(_ name: String) -> String { "tile.\(name)" }
        /// For example "promotion.queen".
        public static func promotion(_ kindName: String) -> String { "promotion.\(kindName)" }
    }

    public enum Leaderboard {
        public static let close = "leaderboard.close"
        /// The player's own place, pinned along the bottom while their row is out of sight.
        public static let ownPlace = "leaderboard.ownPlace"
        /// The player's own row in the list.
        public static let ownRow = "leaderboard.ownRow"
        /// Anyone else's row in the list, by place: 4 and down.
        public static func row(_ rank: Int) -> String { "leaderboard.row.\(rank)" }
    }

    public enum Profile {
        /// A Game Center player's picture, which opens their profile in Game Center.
        public static let picture = "profile.picture"
        public static let name = "profile.name"
        /// The pencil beside the name, which only a player without Game Center has.
        public static let editName = "profile.editName"
        /// The player's rating, a tap on which opens the leaderboard, though it is not a button.
        public static let rating = "profile.rating"
        public static let country = "profile.country"
        /// Signing out and deleting the account, which only a player without Game Center has.
        public static let signOut = "profile.signOut"
        public static let deleteAccount = "profile.deleteAccount"
        /// The way in to Game Center: on a guest's card, and under the achievements of a player with
        /// an account but no Game Center.
        public static let gameCenterSignIn = "profile.gameCenterSignIn"
        /// A Game Center player's button at the top left, which opens Game Center over the app.
        public static let gameCenter = "profile.gameCenter"
        /// The guest's small link that unfolds Apple and Google, for a 1.x account.
        public static let returningSignIn = "profile.returningSignIn"
        /// Under the rating and the country, what turns the achievements into the player's past games
        /// and back; a game's row, by its place in the list from 1; and the way back from a game,
        /// at the top left.
        public static let listSwitch = "profile.listSwitch"
        public static func historyGame(_ number: Int) -> String { "profile.history.\(number)" }
        public static let back = "profile.back"
        /// An achievement's row, by its local id, such as "hex_machina".
        public static func achievement(_ id: String) -> String { "profile.achievement.\(id)" }
    }

    /// The Learn tab: the rules, as a book.
    public enum Learn {
        /// A page of the rules, by its number from 1.
        public static func page(_ number: Int) -> String { "learn.page.\(number)" }
        /// The table of contents at the top bar's right.
        public static let contents = "learn.contents"
        /// A line of the table of contents, by the number of the page it turns to.
        public static func entry(_ number: Int) -> String { "learn.entry.\(number)" }
        /// The way back a page and the way on: at the foot of the book, and on the Mac in the
        /// window's toolbar.
        public static let previousPage = "learn.previousPage"
        public static let nextPage = "learn.nextPage"
    }

    public enum Settings {
        public static let highlightToggle = "settings.highlight"
        public static let lowMotionToggle = "settings.lowMotion"
        public static let coordinatesToggle = "settings.coordinates"
        public static let soundEffectsToggle = "settings.soundEffects"
        public static let backgroundMusicToggle = "settings.backgroundMusic"
        public static let turnNotificationToggle = "settings.turnNotification"
        public static let puzzleReminderToggle = "settings.puzzleReminder"
        /// The row of theme swatches, and each swatch by its `AppTheme` id ("green").
        public static let themePicker = "settings.theme"
        public static func theme(_ id: String) -> String { "settings.theme.\(id)" }
        /// The sheet's close button, on iPhone and iPad. The Mac's settings are a window of their own.
        public static let close = "settings.close"
    }
}
