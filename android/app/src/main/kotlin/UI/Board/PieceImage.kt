package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/// A piece's artwork, found by its side and its kind's name. On the board, and wherever the app
/// shows a piece off it: the pieces taken, in a game's player bars. As large as fits the frame
/// its modifier gives it.
@Composable
fun PieceImage(piece: Piece, variant: Variant, modifier: Modifier = Modifier) {
  Image(pieceImageName(piece = piece, variant = variant), modifier)
}

/// The artwork's name in the iOS asset catalog, "white_king".
fun pieceImageName(piece: Piece, variant: Variant): String {
  val kind = variant.kind(withID = piece.kind)?.name ?: ""
  return "${piece.side.name}_$kind"
}

// `Side.name`, which names artwork and translations ("white", "black"), is Kotlin's own name of
// the case.
