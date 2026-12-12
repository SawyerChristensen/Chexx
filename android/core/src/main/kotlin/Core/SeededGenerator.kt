package com.owlorchard.hexchess

/// The same numbers for the same seed, so a test or a match can be repeated.
///
/// ANDROID: a class, where the Swift is a struct handed on `inout`: whoever is given one draws
/// from the same run of numbers. `copy()` where the Swift assigns one to keep it.
class SeededGenerator private constructor(private var state: ULong, @Suppress("UNUSED_PARAMETER") unused: Unit) {
  constructor(seed: ULong) : this(seed * 0x9E37_79B9_7F4A_7C15uL + 1uL, Unit)

  fun next(): ULong {
    state += 0x9E37_79B9_7F4A_7C15uL
    var z = state
    z = (z xor (z shr 30)) * 0xBF58_476D_1CE4_E5B9uL
    z = (z xor (z shr 27)) * 0x94D0_49BB_1331_11EBuL
    return z xor (z shr 31)
  }

  fun copy(): SeededGenerator = SeededGenerator(state, Unit)

  // ANDROID: what follows is Swift's standard library (`RandomNumberGenerator.next(upperBound:)`,
  // `Int.random(in:using:)`, `randomElement(using:)`, `shuffled(using:)`), which the Swift calls
  // with one of these. Written out here so that the same seed picks the same move on both
  // platforms.

  /// A number under `upperBound`, each as likely as the next: Lemire's method, as Swift draws it.
  fun next(upperBound: ULong): ULong {
    require(upperBound != 0uL) { "upperBound cannot be zero." }
    var random = next()
    var low = random * upperBound
    if (low < upperBound) {
      val t = (0uL - upperBound) % upperBound
      while (low < t) {
        random = next()
        low = random * upperBound
      }
    }
    return multipliedHigh(random, upperBound)
  }

  /// The upper half of a 64 by 64 bit product.
  private fun multipliedHigh(a: ULong, b: ULong): ULong {
    val aLow = a and 0xFFFF_FFFFuL
    val aHigh = a shr 32
    val bLow = b and 0xFFFF_FFFFuL
    val bHigh = b shr 32
    val low = aLow * bLow
    val middle = aHigh * bLow + (low shr 32)
    val other = aLow * bHigh + (middle and 0xFFFF_FFFFuL)
    return aHigh * bHigh + (middle shr 32) + (other shr 32)
  }
}

/// Swift's `Int.random(in: 0..<100, using: &random)`: ``Int.random(`in` = 0..<100, using = random)``.
fun Int.Companion.random(`in`: IntRange, using: SeededGenerator): Int {
  require(!`in`.isEmpty()) { "Can't get random value with an empty range" }
  val delta = (`in`.last.toLong() - `in`.first.toLong() + 1).toULong()
  return (`in`.first.toLong() + using.next(upperBound = delta).toLong()).toInt()
}

/// Swift's `randomElement(using:)`.
fun <T> List<T>.randomElement(using: SeededGenerator): T? {
  if (isEmpty()) return null
  return this[Int.random(`in` = 0 until size, using = using)]
}

/// Swift's `shuffle(using:)`.
fun <T> MutableList<T>.shuffle(using: SeededGenerator) {
  var amount = size
  var current = 0
  while (amount > 1) {
    val random = Int.random(`in` = 0 until amount, using = using)
    amount -= 1
    val other = current + random
    val held = this[current]
    this[current] = this[other]
    this[other] = held
    current += 1
  }
}

/// Swift's `shuffled(using:)`.
fun <T> List<T>.shuffled(using: SeededGenerator): List<T> {
  val result = toMutableList()
  result.shuffle(using = using)
  return result
}
