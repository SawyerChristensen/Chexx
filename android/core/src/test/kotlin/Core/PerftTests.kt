package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Test

/// Counts of every way to play the opening. 51 is Gliński's published figure; the rest of his were
/// measured three ways that agree: two generators, and 1.x with its en passant bug fixed.
class PerftTests {
  @Test fun glinski() {
    for ((depth, count) in listOf(1 to 51L, 2 to 2_586L, 3 to 137_858L)) {
      assertEquals(count, Position(Variant.glinski).perft(depth))
    }
  }

  /// A second or so on the JVM.
  @Test fun glinskiDepth4() {
    assertEquals(7_282_418L, Position(Variant.glinski).perft(4))
  }

  /// No counts for McCooey's game are published. These were measured two ways that agree: this
  /// generator, and a separate one written from the rules alone for the purpose, sharing no code
  /// with it, which also gives every Gliński figure above, depth 4 included. Depth 1 was counted
  /// by hand too: 13 pawn moves (the f-pawn pushes one), 5 for each knight and 8 for the bishop
  /// on f3; nothing else can move.
  @Test fun mccooey() {
    for ((depth, count) in listOf(1 to 31L, 2 to 947L, 3 to 33_307L)) {
      assertEquals(count, Position(Variant.mccooey).perft(depth))
    }
  }

  @Test fun mccooeyDepth4() {
    assertEquals(1_157_852L, Position(Variant.mccooey).perft(4))
  }
}
