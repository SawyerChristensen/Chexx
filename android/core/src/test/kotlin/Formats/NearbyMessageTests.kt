package com.owlorchard.hexchess

import kotlin.math.ceil
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NearbyMessageTests {
  @Test fun aMessageReadsBackAsItWasWritten() {
    val hello = NearbyMessage(
      NearbyMessage.Kind.hello, from = "a1", number = 3, partner = "b2", seen = 2, name = "Zoë", variant = "glinski",
      variants = listOf("glinski", "mccooey"))
    assertEquals(hello, NearbyMessage(hello.data))

    val moves = NearbyMessage(
      NearbyMessage.Kind.moves, from = "a1", partner = "b2", moves = listOf("f5-f6", "f7-f6", "e4-e5=queen"))
    assertEquals(moves, NearbyMessage(moves.data))
  }

  /// Giving the game up carries the game, as a move does, so the last move is never lost to it.
  @Test fun aResignationCarriesTheMovesBeforeIt() {
    val resign = NearbyMessage(NearbyMessage.Kind.resign, from = "a1", partner = "b2", moves = listOf("f5-f6", "f7-f6"))
    val read = NearbyMessage(resign.data)!!

    assertEquals(resign, read)
    assertEquals(NearbyMessage.Kind.resign, read.kind)
    assertEquals(listOf("f5-f6", "f7-f6"), read.moves)
    assertTrue(String(resign.data, Charsets.UTF_8).contains(""""kind":"resign""""))
  }

  @Test fun aPhotoOfTheMostItMayBeFitsInItsPieces() {
    val photo = NearbyMessage(
      NearbyMessage.Kind.photo, from = "a1", partner = "b2",
      photo = ByteArray(NearbyMessage.photoLimit) { 0xff.toByte() })
    val pieces = NearbyPieces.split(photo.data, number = 1, limit = 180)
    val assembly = NearbyPieces.Assembly()
    val whole = pieces.mapNotNull { assembly.add(it) }
    assertEquals(listOf(photo), whole.map { NearbyMessage(it) })
  }

  /// A later version may say more; this one reads what it knows and skips the rest.
  @Test fun whatALaterVersionAddsIsSkipped() {
    val data = """{"kind":"bye","sender":"a1","partner":"b2","clock":12}""".toByteArray()
    assertEquals(NearbyMessage(NearbyMessage.Kind.bye, from = "a1", partner = "b2"), NearbyMessage(data))
  }

  @Test fun whatIsNotAMessageIsNothing() {
    assertNull(NearbyMessage("hello".toByteArray()))
    assertNull(NearbyMessage("""{"kind":"rematch","sender":"a1"}""".toByteArray()))
  }

  // ANDROID: not in the Swift's tests. What an iPhone's `JSONEncoder` wrote for these messages
  // (December 2026): its keys in no order, a `/` as `\/`, a photo in base64, and nothing for nil.
  @Test fun whatAnIPhoneWritesIsRead() {
    val photo = """{"sender":"a\/1","photo":"\/\/\/+PwE=","kind":"photo","moves":["f5-f6"],"paired":true}"""
    assertEquals(
      NearbyMessage(
        NearbyMessage.Kind.photo, from = "a/1", paired = true, moves = listOf("f5-f6"),
        photo = byteArrayOf(0xff.toByte(), 0xff.toByte(), 0xfe.toByte(), 0x3f, 0x01)),
      NearbyMessage(photo.toByteArray()))
    // As `Data(base64Encoded:)` refuses a photo, so is it refused here: the whole message.
    assertNull(NearbyMessage("""{"kind":"photo","sender":"s","photo":"//4/AQ"}""".toByteArray()))
    assertNull(NearbyMessage("""{"kind":"photo","sender":"s","photo":"//4/\nAQ=="}""".toByteArray()))
  }

  /// What this writes, an iPhone reads: its own keys, nothing for nil, a photo in base64.
  @Test fun aMessageIsWrittenAsTheIPhoneReadsIt() {
    val hello = NearbyMessage(
      NearbyMessage.Kind.hello, from = "a1", number = 3, partner = "b2", seen = 2, paired = false, name = "Zoë",
      variant = "glinski", variants = listOf("glinski"))
    assertEquals(
      """{"kind":"hello","sender":"a1","number":3,"partner":"b2","seen":2,"paired":false,"name":"Zoë","variant":"glinski","variants":["glinski"]}""",
      String(hello.data, Charsets.UTF_8))
    val photo = NearbyMessage(NearbyMessage.Kind.photo, from = "a1", photo = byteArrayOf(0xff.toByte(), 0xfe.toByte(), 0x3f, 0x01))
    assertEquals("""{"kind":"photo","sender":"a1","photo":"//4/AQ=="}""", String(photo.data, Charsets.UTF_8))
  }

  @Test fun aMessageCutIntoPiecesComesBackWhole() {
    for (length in listOf(0, 1, 176, 177, 178, 1_000)) {
      val data = ByteArray(length) { (it * 7).toByte() }
      val pieces = NearbyPieces.split(data, number = 9, limit = 180)
      assertTrue(pieces.all { it.size <= 180 })
      assertEquals(maxOf(1, ceil(length / 177.0).toInt()), pieces.size)
      // Each piece starts with the message's number, its place, and how many there are.
      pieces.forEachIndexed { index, piece ->
        assertArrayEquals(byteArrayOf(9, index.toByte(), pieces.size.toByte()), piece.copyOfRange(0, 3))
      }

      val assembly = NearbyPieces.Assembly()
      val heard = pieces.map { assembly.add(it) }
      assertTrue(heard.dropLast(1).all { it == null })
      assertArrayEquals(data, heard.last())
    }
  }

  /// A message cut off part way, by a link that dropped, is forgotten when the next one starts.
  @Test fun aMessageCutOffIsDroppedForTheNext() {
    val first = NearbyPieces.split(ByteArray(400) { 1 }, number = 1, limit = 180)
    val second = NearbyPieces.split(ByteArray(400) { 2 }, number = 2, limit = 180)
    val assembly = NearbyPieces.Assembly()
    assertNull(assembly.add(first[0]))
    assertTrue(second.dropLast(1).all { assembly.add(it) == null })
    assertArrayEquals(ByteArray(400) { 2 }, assembly.add(second.last()))
  }

  /// The message's number wraps round, as the Swift's `UInt8` does.
  @Test fun aNumberPastAByteWrapsRound() {
    assertEquals(0.toByte(), NearbyPieces.split(ByteArray(1), number = 256, limit = 180)[0][0])
    assertEquals(0xff.toByte(), NearbyPieces.split(ByteArray(1), number = 255.toUByte(), limit = 180)[0][0])
  }
}
