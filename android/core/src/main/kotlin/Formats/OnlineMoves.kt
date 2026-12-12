package com.owlorchard.hexchess

/// The `hexPgn` field of a 1.x online game's document: the 1.x bytes as an array of whole numbers,
/// empty until the first move. 1.x reads it, so it is permanent.
///
/// The Hex Chess server sends each move on its own, as the two numbers 1.x writes for it
/// (`docs/CLOUDFLARE_PLAN.md` §4.2): `pair(for:)` and `move(from:ply:)`.
object OnlineMoves {
  fun moves(from: List<Int>): List<Move> {
    for (number in from) {
      if (number !in 0..255) throw FormatError.unreadableMove("$number")
    }
    return HexPgnV1.moves(from = from)
  }

  fun field(`for`: List<Move>): List<Int> = HexPgnV1.bytes(`for` = `for`)

  /// One move as the server sends it: from and to, a promotion adding 91 to 94 to the second.
  fun pair(`for`: Move): List<Int> = HexPgnV1.bytes(`for` = listOf(`for`)).drop(1)

  /// The move the server sent as the `ply`th of the game, counted from 0: White's when it is
  /// even.
  fun move(from: List<Int>, ply: Int): Move {
    val pair = from
    if (pair.size != 2 || ply < 0) throw FormatError.unreadableMove("$pair")
    val side = if (ply % 2 == 0) Side.white else Side.black
    if (pair[0] !in 0..255 || pair[1] !in 0..255) throw FormatError.unreadableMove("$pair")
    return HexPgnV1.move(pair[0], pair[1], by = side)
  }
}
