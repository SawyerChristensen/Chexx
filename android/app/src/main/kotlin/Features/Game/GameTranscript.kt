package com.owlorchard.hexchess

/// A finished game in words: the app's name and the variant's, who played, how it ended, and the
/// moves as the bar over the board writes them, numbered in pairs with the score after them, as a
/// chess game is written down. Then, on a line of its own, the link that opens the game in Hex
/// Chess to step through (`SharedGame`).
///
///     Hex Chess · Gliński
///     White: Sam (1512)
///     Black: Ada (1498)
///     Sam wins by Checkmate!
///
///     1. e5 Ng9 2. Nf4 Rh8 3. Nxi7# 1–0
///
///     https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=…&b=Ada&bi=…&m=5Wt4uc…
///
/// The words are for people to read. Nothing reads them back, and nothing could: the notation is
/// 1.x's, which does not tell apart two pieces able to reach the same tile (`MoveRecord`). The
/// link is what the app reads: every move exactly, and who played.
///
/// The game-over card's Share sends the link alone (`GameShare`), and takes its mail's subject
/// from `title`: in a message the link shows the finished board, and beside that the game written
/// out was too much to read (Sawyer, December 2026). So `text` is sent nowhere now.
data class GameTranscript(
    /// The app's name and the variant's.
    val title: String,
    /// White's line and then Black's, each only for a seat with a name of its own.
    val players: List<String>,
    /// For example "Sam wins by Checkmate!".
    val result: String,
    /// Every move in notation, White's first.
    val moves: List<String>,
    /// Nil for a draw.
    val winner: Side?,
    /// Opens the game in Hex Chess, to step through, as the Swift's `URL` written out. Nil for a
    /// game no link carries: one longer than any is (`SharedGame.longestGame`).
    val link: String?,
) {
    /// The game written out in full.
    val text: String
        get() = (listOf(title) + players + listOf(result, "", movetext) + (link?.let { listOf("", it) } ?: emptyList()))
            .joinToString("\n")

    /// "1. e5 Ng9 2. Nf4 1–0": the moves in pairs, each pair numbered, then the score.
    val movetext: String
        get() {
            val pairs = (moves.indices step 2).map { first ->
                "${first / 2 + 1}. " + moves.subList(first, minOf(first + 2, moves.size)).joinToString(" ")
            }
            return (pairs + listOf(score)).joinToString(" ")
        }

    /// White's score, then Black's.
    private val score: String
        get() = when (winner) {
            Side.white -> "1–0"
            Side.black -> "0–1"
            null -> "½–½"
        }

    /// `game`, which is over, as its card names its players and says how it ended.
    constructor(game: Game, seats: GameSeats, result: String) : this(
        title = L("Hex Chess") + " · " + game.variant.localizedName,
        players = listOfNotNull(seats.white.transcriptLine, seats.black.transcriptLine),
        result = result,
        moves = game.records.map { it.notation },
        winner = game.outcome?.let { game.variant.winner(of = it) },
        link = SharedGame(game, white = seats.white.shared, black = seats.black.shared)?.let {
            try {
                it.url()
            } catch (_: Exception) {
                null
            }
        },
    )
}

/// "White: Sam (1512)", or "Black: CPU (Hard)". Nil for a seat nobody elsewhere would know by
/// its name: the text is read by someone who was not at the board.
private val GameSeat.transcriptLine: String?
    get() {
        val transcriptName = transcriptName ?: return null
        var line = GameSeats.name(of = side) + ": " + transcriptName
        if (rating != null) line += " ($rating)"
        return line
    }

/// "Sam", or "CPU (Hard)"; nil for a seat known only by its colour, or as "You".
private val GameSeat.transcriptName: String?
    get() = if (isNameless || isEmpty) null else if (isCPU) "CPU ($name)" else name

/// Who sat here, as the game's link says it: by the same name, and by their id on the server.
private val GameSeat.shared: SharedGame.Player
    get() = SharedGame.Player(name = transcriptName, id = playerID)
