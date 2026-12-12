package com.owlorchard.hexchess

/// Positions already searched, so reaching one another way costs nothing. A fixed size: 1.x's grew
/// for as long as a game lasted.
///
/// ANDROID: an entry is 16 bytes here as in the Swift: its hash in one `Long` and the rest packed
/// into the next, side by side in one array. An array of objects would be several times the size,
/// and reading one would make garbage in the search's innermost loop.
internal class TranspositionTable(bits: Int = 19) {
  enum class Bound(val rawValue: Int) {
    none(0), exact(1), atLeast(2), atMost(3)
  }

  /// All of an entry but its hash: the move in the low half, then eight bits of flags, eight of
  /// depth and sixteen of score. `Entry.none`, which `exists` tells from the rest, where the
  /// Swift's subscript gives nil.
  @JvmInline
  value class Entry(val bits: Long) {
    val move: Move get() = Move(bits.toInt())
    val score: Int get() = (bits shr 48).toInt()
    val depth: Int get() = (bits shr 40).toByte().toInt()

    /// Two bits of `Bound`, six of age.
    val flags: Int get() = (bits shr 32).toInt() and 0xFF

    val bound: Bound
      get() = when (flags and 3) {
        1 -> Bound.exact
        2 -> Bound.atLeast
        3 -> Bound.atMost
        else -> Bound.none
      }
    val age: Int get() = flags shr 2
    val exists: Boolean get() = flags and 3 != 0

    companion object {
      val none = Entry(0)

      fun packed(move: Move, score: Int, depth: Int, flags: Int): Entry = Entry(
        (move.packed.toLong() and 0xFFFF_FFFFL) or ((flags.toLong() and 0xFF) shl 32)
          or ((depth.toLong() and 0xFF) shl 40) or (score.toLong() shl 48))
    }
  }

  /// A hash, then its `Entry`, for each slot.
  private val entries: LongArray
  private val mask: Long
  private var age = 0

  /// - Parameter bits: the size is two to this power, at 16 bytes each. 19 bits is 8 MB.
  init {
    val count = 1 shl bits
    mask = (count - 1).toLong()
    entries = LongArray(count * 2)
  }

  /// Entries from before are replaced first.
  fun startNewSearch() {
    age = (age + 1) and 63
  }

  operator fun get(hash: ULong): Entry {
    val slot = (hash.toLong() and mask).toInt() * 2
    val entry = Entry(entries[slot + 1])
    return if (entries[slot] == hash.toLong() && entry.exists) entry else Entry.none
  }

  /// Mate scores count from this position rather than from the root, so they stay true when it
  /// is reached another way.
  fun store(hash: ULong, move: Move, score: Int, depth: Int, ply: Int, bound: Bound) {
    val slot = (hash.toLong() and mask).toInt() * 2
    val oldHash = entries[slot]
    val old = Entry(entries[slot + 1])
    if (old.exists && old.age == age && oldHash != hash.toLong() && old.depth > depth) return

    val kept = if (move == Move.none && oldHash == hash.toLong()) old.move else move
    entries[slot] = hash.toLong()
    entries[slot + 1] = Entry.packed(
      move = kept,
      // `Int16(clamping:)` and `Int8(clamping:)`.
      score = Score.fromNode(score, ply).coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()),
      depth = depth.coerceIn(Byte.MIN_VALUE.toInt(), Byte.MAX_VALUE.toInt()),
      flags = bound.rawValue or (age shl 2)).bits
  }
}

/// Stands for "no move" where an optional would cost an object.
internal val Move.Companion.none: Move get() = Move(from = Cell(index = 0), to = Cell(index = 0))
