package com.owlorchard.hexchess

/// The last move in words, "Rook to i5" or "Bishop took pawn on k7": the piece a pawn became, if
/// it promoted. Null before the first move. Who moved goes without saying: whoever is not to move
/// now.
///
/// ANDROID: the words are `LiveGame.moveWords`'s, written out here, since the Live Activity it
/// belongs to is not on Android; Korean's particles (`KoreanParticles`) are left as the catalog
/// has them. A piece's name is its `piece_` string (`PieceKind.localizedName`, `Strings.swift`).
val Game.lastMoveLine: String?
  get() {
    val record = lastMove ?: return null
    val mover = variant.kind(withID = record.move.promotion ?: record.piece.kind) ?: return null
    val taken = record.captured?.let { variant.kind(withID = it.kind) }
    val tile = board.name(of = record.move.to)
    if (taken == null) return L("%@ to %@", L("piece_${mover.name}"), tile)
    // A piece's name inside a sentence: English writes it in lower case ("the rook").
    val took = L("piece_${taken.name}")
    val name = if (java.util.Locale.getDefault().language == "en") took.lowercase() else took
    return L("%@ took %@ on %@", L("piece_${mover.name}"), name, tile)
  }
