package com.owlorchard.hexchess

// A fixed list in one block of memory.
//
// The tables behind move generation are read millions of times a second.
//
// ANDROID: the Swift's `FlatArray<Element>` is an `IntArray`, a `BooleanArray` or a `LongArray`
// here: a Kotlin array of numbers is one block of memory already, and a generic one would box
// every number.

/// A fixed list of lists of small numbers, stored end to end.
///
/// ANDROID: the Swift hands out a row as a buffer to loop over. Here a loop that must not
/// allocate reads `values` from `starts[row]` up to `starts[row + 1]` itself; `get` copies the
/// row out, for everything else.
class FlatLists internal constructor(rows: List<IntArray>) {
  /// Where each row begins in `values`, and after the last, where it ends.
  @JvmField val starts: IntArray
  @JvmField val values: IntArray

  init {
    val starts = IntArray(rows.size + 1)
    for ((index, row) in rows.withIndex()) starts[index + 1] = starts[index] + row.size
    val values = IntArray(starts[rows.size])
    for ((index, row) in rows.withIndex()) row.copyInto(values, destinationOffset = starts[index])
    this.starts = starts
    this.values = values
  }

  operator fun get(row: Int): IntArray = values.copyOfRange(starts[row], starts[row + 1])

  fun count(row: Int): Int = starts[row + 1] - starts[row]

  /// The row's first number, or -1 if it has none.
  fun first(row: Int): Int = if (starts[row] < starts[row + 1]) values[starts[row]] else -1

  /// Where a number is in a row, or -1.
  fun firstIndex(row: Int, of: Int): Int {
    val start = starts[row]
    for (index in start until starts[row + 1]) if (values[index] == of) return index - start
    return -1
  }

  fun contains(row: Int, value: Int): Boolean = firstIndex(row, of = value) >= 0
}
