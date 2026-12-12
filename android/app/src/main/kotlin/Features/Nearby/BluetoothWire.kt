package com.owlorchard.hexchess

/// What `BluetoothLink` says that is not the radio's own doing, kept apart from Android's
/// Bluetooth classes so that a test on a Mac holds it to the iPhone's bytes
/// (`BluetoothWireTests`): the names on the air, which of two devices connects, how long a piece
/// may be, and how a message is cut up and put back together. Each number is
/// `BluetoothLink.swift`'s. (No Swift file of this name: there it is all in `BluetoothLink`.)
object BluetoothWire {
    /// Hex Chess's own, so that nothing else's devices are connected to.
    const val serviceUUID = "8C3E4A10-5B2D-4F6E-9A71-0D2C6B8E4F35"
    const val characteristicUUID = "8C3E4A11-5B2D-4F6E-9A71-0D2C6B8E4F35"

    /// The client characteristic configuration descriptor, which a subscription is written to.
    /// CoreBluetooth adds it to a characteristic that notifies; Android has the app add it.
    const val configurationUUID = "00002902-0000-1000-8000-00805F9B34FB"

    /// The longest a write or notification is cut to, where every link takes it in one go: what any
    /// device since Bluetooth 4.2 does.
    const val pieceLimit = 180

    /// How much of the token is advertised.
    const val advertisedLength = 8

    /// What a link's MTU is until the two have agreed on a larger one.
    const val defaultMTU = 23

    /// The bytes of an MTU that a write or a notification's own header takes.
    const val attHeader = 3

    /// The MTU asked for of a device connected to: the most Android asks for. The other device
    /// answers with the most it takes (an iPhone, 185 or more), and the pieces are cut to that.
    const val requestedMTU = 517

    /// What is advertised of `token`: an iPhone as its name, beside the service; an Android phone,
    /// which may advertise no name but the phone's own, as the service's data.
    fun advertised(token: String): String = token.take(advertisedLength)

    /// Whether this device connects to one it has found. Of two devices that see each other, the
    /// one whose token is lower connects, and the other waits to be connected to; a device that
    /// cannot read the other's, or reads the same eight, connects anyway.
    ///
    /// - Parameter theirs: what the other device advertises of its token, if it could be read.
    fun connects(token: String, theirs: String?): Boolean {
        if (theirs.isNullOrEmpty()) return true
        return theirs >= token.take(theirs.length)
    }

    /// The most every link takes in one write or notification, up to `pieceLimit`.
    ///
    /// - Parameter mtus: the MTU agreed with each device written to or notified. (CoreBluetooth
    ///   gives the iPhone the same number with the header already taken off,
    ///   `maximumWriteValueLength` and `maximumUpdateValueLength`.)
    fun pieceLimit(mtus: Collection<Int>): Int = mtus.fold(pieceLimit) { limit, mtu -> minOf(limit, mtu - attHeader) }
}

/// The pieces of the messages going out and coming in on one `BluetoothLink` (`NearbyPieces`).
class BluetoothFraming {
    /// The way a piece came. A device connected both ways sends each message both ways, and their
    /// pieces must not mix: one way can fall a long message behind the other.
    data class Source(val way: Way, val address: String) {
        enum class Way {
            /// Notified by a device this one connected to.
            notification,

            /// Written by a device connected to this one.
            write,
        }
    }

    /// The next message's number: one byte on the air, which wraps round (the Swift's `&+= 1`).
    var messageNumber = 0
        private set

    /// Messages coming in, by the way they come.
    private val assemblies = mutableMapOf<Source, NearbyPieces.Assembly>()

    /// `data` in pieces of `limit` bytes at most, under the next number.
    fun split(data: ByteArray, limit: Int): List<ByteArray> {
        val pieces = NearbyPieces.split(data, number = messageNumber, limit = limit)
        messageNumber = (messageNumber + 1) and 0xFF
        return pieces
    }

    /// The whole message, once `piece` was the last of it missing from `source`.
    fun receive(piece: ByteArray, from: Source): ByteArray? =
        assemblies.getOrPut(from) { NearbyPieces.Assembly() }.add(piece)

    /// The device is gone that way, and what it had begun to say with it.
    fun forget(source: Source) {
        assemblies.remove(source)
    }

    fun forgetAll() {
        assemblies.clear()
    }
}
