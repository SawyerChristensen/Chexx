package com.owlorchard.hexchess

/// SwiftUI's `Edge`, and `Edge.Set`, the option set of them: `Edge.Set.leading`,
/// `Edge.Set.horizontal`, `Edge.Set()` for none (the Swift's `[]`), `a + b` for `[a, b]`.
enum class Edge {
  top, leading, bottom, trailing;

  /// Swift's `OptionSet` of edges, one bit each in `Edge`'s order.
  data class Set(val rawValue: Int = 0) {
    constructor(edge: Edge) : this(1 shl edge.ordinal)

    val isEmpty: Boolean get() = rawValue == 0
    fun contains(edge: Edge): Boolean = rawValue and (1 shl edge.ordinal) != 0
    fun contains(edges: Set): Boolean = rawValue and edges.rawValue == edges.rawValue
    operator fun plus(other: Set): Set = Set(rawValue or other.rawValue)

    companion object {
      val top = Set(Edge.top)
      val leading = Set(Edge.leading)
      val bottom = Set(Edge.bottom)
      val trailing = Set(Edge.trailing)
      val horizontal = leading + trailing
      val vertical = top + bottom
      val all = horizontal + vertical
    }
  }
}

/// SwiftUI's `HorizontalEdge`.
enum class HorizontalEdge { leading, trailing }
