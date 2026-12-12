package com.owlorchard.hexchess

import java.io.File
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/// What `BluetoothLink` puts on the air, apart from the radio (`BluetoothWire`,
/// `BluetoothFraming`), held to bytes worked out from `BluetoothLink.swift` and
/// `NearbyMessage.swift`: an iPhone must read every one, and write the same. No Swift original;
/// the radio itself only two phones test.
class BluetoothWireTests {
    private fun bytes(vararg values: Int) = ByteArray(values.size) { values[it].toByte() }

    // MARK: - Names on the air

    /// The numbers here are the Swift's own, read from the iPhone's source where it is at hand.
    @Test fun testTheNamesAndLimitsAreTheIPhones() {
        assertEquals("8C3E4A10-5B2D-4F6E-9A71-0D2C6B8E4F35", BluetoothWire.serviceUUID)
        assertEquals("8C3E4A11-5B2D-4F6E-9A71-0D2C6B8E4F35", BluetoothWire.characteristicUUID)
        assertEquals(180, BluetoothWire.pieceLimit)
        assertEquals(8, BluetoothWire.advertisedLength)

        val swift = swiftSource()
        assumeTrue("the iOS project is not at hand", swift != null)
        val source = swift!!
        assertTrue(source.contains("serviceUUID = CBUUID(string: \"${BluetoothWire.serviceUUID}\")"))
        assertTrue(source.contains("characteristicUUID = CBUUID(string: \"${BluetoothWire.characteristicUUID}\")"))
        assertTrue(source.contains("static let pieceLimit = ${BluetoothWire.pieceLimit}\n"))
        assertTrue(source.contains("static let advertisedLength = ${BluetoothWire.advertisedLength}\n"))
        assertTrue(source.contains("properties: [.write, .notify], value: nil, permissions: [.writeable]"))
        assertTrue(source.contains("type: .withResponse"))
    }

    @Test fun testTheTokensFirstEightCharactersAreAdvertised() {
        assertEquals("0a1b2c3d", BluetoothWire.advertised("0a1b2c3d4e5f6071"))
        assertEquals("abc", BluetoothWire.advertised("abc"))
    }

    // MARK: - Who connects

    /// The Swift's `theirs < String(token.prefix(theirs.count))` is the one that waits.
    @Test fun testTheLowerTokenConnects() {
        val token = "7a1b2c3d4e5f6071"
        assertTrue("theirs is higher: this one connects", BluetoothWire.connects(token, theirs = "7a1b2c3e"))
        assertTrue(BluetoothWire.connects(token, theirs = "ffffffff"))
        assertFalse("theirs is lower: it connects", BluetoothWire.connects(token, theirs = "7a1b2c3c"))
        assertFalse(BluetoothWire.connects(token, theirs = "00000000"))
    }

    @Test fun testADeviceThatReadsNoNameOrTheSameEightConnectsAnyway() {
        val token = "7a1b2c3d4e5f6071"
        assertTrue(BluetoothWire.connects(token, theirs = null))
        assertTrue(BluetoothWire.connects(token, theirs = ""))
        assertTrue(BluetoothWire.connects(token, theirs = "7a1b2c3d"))
        // A name cut shorter than eight is compared with as much of this token.
        assertTrue(BluetoothWire.connects(token, theirs = "7a1b"))
        assertFalse(BluetoothWire.connects(token, theirs = "7a1a"))
    }

    /// Of two devices with different first eights exactly one connects, whichever asks.
    @Test fun testOfTwoTokensExactlyOneConnects() {
        val (a, b) = Pair("0000000000000001", "f000000000000002")
        assertTrue(BluetoothWire.connects(a, theirs = BluetoothWire.advertised(b)))
        assertFalse(BluetoothWire.connects(b, theirs = BluetoothWire.advertised(a)))
    }

    // MARK: - How long a piece is

    @Test fun testAPieceIsCutToTheLeastEveryLinkTakes() {
        assertEquals("no link yet", 180, BluetoothWire.pieceLimit(emptyList()))
        assertEquals(180, BluetoothWire.pieceLimit(listOf(517)))
        assertEquals("an iPhone's 185, less the header, is over the limit", 180, BluetoothWire.pieceLimit(listOf(185)))
        assertEquals(180, BluetoothWire.pieceLimit(listOf(183)))
        assertEquals(179, BluetoothWire.pieceLimit(listOf(182)))
        assertEquals("a link that agreed on nothing", 20, BluetoothWire.pieceLimit(listOf(23)))
        assertEquals("the least of them all", 97, BluetoothWire.pieceLimit(listOf(517, 100, 185)))
    }

    // MARK: - Pieces

    /// `NearbyPieces.split(Data([1, 2, 3, 4, 5]), number: 0, limit: 5)` on the iPhone: two bytes of
    /// room after the three of the header.
    @Test fun testAMessageGoesOutAsTheIPhonesPieces() {
        val framing = BluetoothFraming()

        val pieces = framing.split(bytes(1, 2, 3, 4, 5), limit = 5)

        assertEquals(3, pieces.size)
        assertArrayEquals(bytes(0, 0, 3, 1, 2), pieces[0])
        assertArrayEquals(bytes(0, 1, 3, 3, 4), pieces[1])
        assertArrayEquals(bytes(0, 2, 3, 5), pieces[2])
    }

    @Test fun testAMessageThatFitsIsOnePieceAndAnEmptyOneToo() {
        val framing = BluetoothFraming()

        val whole = framing.split(bytes(9, 8, 7), limit = 180)
        val empty = framing.split(ByteArray(0), limit = 180)

        assertEquals(1, whole.size)
        assertArrayEquals(bytes(0, 0, 1, 9, 8, 7), whole[0])
        assertEquals(1, empty.size)
        assertArrayEquals("the second message, of no bytes", bytes(1, 0, 1), empty[0])
    }

    /// A photo of 400 bytes over a link that takes 180: 177 of it to a piece.
    @Test fun testAPhotoIsCutAtTheLimit() {
        val framing = BluetoothFraming()
        val photo = ByteArray(400) { (it % 251).toByte() }

        val pieces = framing.split(photo, limit = BluetoothWire.pieceLimit(listOf(517)))

        assertEquals(listOf(180, 180, 49), pieces.map { it.size })
        assertArrayEquals(bytes(0, 0, 3), pieces[0].copyOf(3))
        assertArrayEquals(bytes(0, 1, 3), pieces[1].copyOf(3))
        assertArrayEquals(bytes(0, 2, 3), pieces[2].copyOf(3))
        assertArrayEquals(photo.copyOfRange(177, 354), pieces[1].copyOfRange(3, 180))
    }

    /// One byte on the air, counted up for every message whether or not anyone hears it, and
    /// round again after 255 (the Swift's `messageNumber &+= 1`).
    @Test fun testTheMessagesNumberCountsUpAndWrapsRound() {
        val framing = BluetoothFraming()

        val numbers = (0 until 258).map { framing.split(bytes(1), limit = 180)[0][0].toInt() and 0xFF }

        assertEquals(listOf(0, 1, 2), numbers.take(3))
        assertEquals(listOf(254, 255, 0, 1), numbers.drop(254))
    }

    /// More than 255 pieces cannot be numbered: nothing goes, and the number is spent all the same.
    @Test fun testAMessageOfTooManyPiecesIsNotSent() {
        val framing = BluetoothFraming()

        assertEquals(emptyList<ByteArray>(), framing.split(ByteArray(17 * 255 + 1), limit = 20))
        assertEquals(255, framing.split(ByteArray(17 * 255), limit = 20).size)
        assertEquals(2, framing.messageNumber)
    }

    // MARK: - Putting together

    @Test fun testPiecesArePutBackTogetherInAnyOrder() {
        val source = BluetoothFraming.Source(BluetoothFraming.Source.Way.write, "AA:BB")
        val framing = BluetoothFraming()

        assertNull(framing.receive(bytes(4, 2, 3, 5), from = source))
        assertNull(framing.receive(bytes(4, 0, 3, 1, 2), from = source))
        val message = framing.receive(bytes(4, 1, 3, 3, 4), from = source)

        assertArrayEquals(bytes(1, 2, 3, 4, 5), message)
    }

    @Test fun testWhatOneFramingCutsAnotherPutsTogether() {
        val (out, back) = Pair(BluetoothFraming(), BluetoothFraming())
        val source = BluetoothFraming.Source(BluetoothFraming.Source.Way.notification, "AA:BB")
        val hello = NearbyMessage(NearbyMessage.Kind.hello, from = "0000000000000001", number = 1, name = "Ada").data

        val heard = out.split(hello, limit = 20).mapNotNull { back.receive(it, from = source) }

        assertEquals(1, heard.size)
        assertEquals(NearbyMessage(hello), NearbyMessage(heard[0]))
        assertEquals("Ada", NearbyMessage(heard[0])?.name)
    }

    /// A device connected both ways sends each message both ways, and one way may be behind the
    /// other: the pieces of each way are kept apart, though they come from one address.
    @Test fun testTheTwoWaysFromOneDeviceDoNotMix() {
        val written = BluetoothFraming.Source(BluetoothFraming.Source.Way.write, "AA:BB")
        val notified = BluetoothFraming.Source(BluetoothFraming.Source.Way.notification, "AA:BB")
        val framing = BluetoothFraming()

        assertNull(framing.receive(bytes(0, 0, 2, 1), from = written))
        assertNull("message 1, by the other way", framing.receive(bytes(1, 0, 2, 7), from = notified))
        assertArrayEquals(bytes(1, 2), framing.receive(bytes(0, 1, 2, 2), from = written))
        assertArrayEquals(bytes(7, 8), framing.receive(bytes(1, 1, 2, 8), from = notified))
    }

    @Test fun testAPieceOfANewMessageDropsWhatWasLeftOfTheOneBefore() {
        val source = BluetoothFraming.Source(BluetoothFraming.Source.Way.write, "AA:BB")
        val framing = BluetoothFraming()

        assertNull(framing.receive(bytes(0, 0, 2, 1), from = source))
        assertNull(framing.receive(bytes(1, 0, 2, 7), from = source))
        assertNull("message 0's first piece was dropped", framing.receive(bytes(0, 1, 2, 2), from = source))
        assertArrayEquals("sent again, it completes", bytes(1, 2), framing.receive(bytes(0, 0, 2, 1), from = source))
    }

    @Test fun testALinkLostTakesWhatItHadBegunToSay() {
        val source = BluetoothFraming.Source(BluetoothFraming.Source.Way.write, "AA:BB")
        val framing = BluetoothFraming()
        assertNull(framing.receive(bytes(0, 0, 2, 1), from = source))

        framing.forget(source)

        assertNull("the first half went with the link", framing.receive(bytes(0, 1, 2, 2), from = source))
    }

    @Test fun testWhatIsNoPieceIsPassedOver() {
        val source = BluetoothFraming.Source(BluetoothFraming.Source.Way.write, "AA:BB")
        val framing = BluetoothFraming()

        assertNull(framing.receive(bytes(0, 0), from = source))
        assertNull("a place past the count", framing.receive(bytes(0, 2, 2, 1), from = source))
        assertNull("no pieces at all", framing.receive(bytes(0, 0, 0), from = source))
    }

    // MARK: -

    /// `BluetoothLink.swift`, from the repository this folder is in or was copied from.
    private fun swiftSource(): String? {
        val path = "HexChess/Features/Nearby/BluetoothLink.swift"
        System.getProperty("hexchess.repo")?.let { File(it, path) }?.takeIf { it.isFile }?.let { return it.readText() }
        var folder: File? = File("").absoluteFile
        while (folder != null) {
            if (File(folder, "Package.swift").isFile && File(folder, path).isFile) return File(folder, path).readText()
            // A copy of the Android folder made elsewhere to build in says where the repository is.
            val properties = File(folder, "gradle.properties").takeIf { it.isFile }?.readLines() ?: emptyList()
            properties.firstOrNull { it.startsWith("appleRepo=") }?.removePrefix("appleRepo=")
                ?.let { File(it, path) }?.takeIf { it.isFile }?.let { return it.readText() }
            folder = folder.parentFile
        }
        return null
    }
}
