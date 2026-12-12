package com.owlorchard.hexchess

/// The hashes of the positions before this one, from the start of the game to the end of the line
/// being searched.
internal class PathHistory {
  /// The `UInt64`s' bits: an array of `ULong` would box them.
  private var hashes = LongArray(1024)
  private var count = 0

  fun start(with: Collection<ULong>) {
    count = 0
    for (hash in with) append(hash)
  }

  fun append(hash: ULong) {
    if (count == hashes.size) grow()
    hashes[count] = hash.toLong()
    count += 1
  }

  fun removeLast() {
    count -= 1
  }

  /// Whether a position with this hash and the same side to move occurred in the last few moves.
  fun contains(hash: ULong, within: Int): Boolean {
    val wanted = hash.toLong()
    val oldest = maxOf(0, count - within)
    var index = count - 4
    while (index >= oldest) {
      if (hashes[index] == wanted) return true
      index -= 2
    }
    return false
  }

  private fun grow() {
    hashes = hashes.copyOf(hashes.size * 2)
  }
}
