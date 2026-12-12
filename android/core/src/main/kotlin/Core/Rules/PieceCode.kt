package com.owlorchard.hexchess

/// A piece packed into a number: the kind in the low four bits, then one bit for Black. Zero is an
/// empty tile.
///
/// ANDROID: the Swift's `Piece(code:)`, which gives nil for an empty tile. A code is an `Int`.
fun Piece(code: Int): Piece? {
  if (code == 0) return null
  return Piece(if (code and 0x10 == 0) Side.white else Side.black, PieceKind.ID(rawValue = code and 0x0F))
}

val Piece.code: Int get() = kind.rawValue or (side.rawValue shl 4)

/// One more than the largest code.
internal val Piece.Companion.codeCount: Int get() = 32

/// The side of a piece code, zero for White.
inline val Int.codeSide: Int get() = this shr 4
inline val Int.codeKind: Int get() = this and 0x0F

/// Stands for "no tile" where a cell is stored as a number.
internal const val noCell = 255
