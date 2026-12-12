@file:SuppressLint("MissingPermission")

package com.owlorchard.hexchess

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat

// The wire, from BluetoothLink.swift and NearbyMessage.swift. An iPhone and an Android phone say
// exactly this to each other:
//
// | What                | The iPhone (CoreBluetooth)                         | Here (android.bluetooth)                          |
// |---------------------|----------------------------------------------------|---------------------------------------------------|
// | Service             | 8C3E4A10-5B2D-4F6E-9A71-0D2C6B8E4F35, primary      | the same                                          |
// | Characteristic      | 8C3E4A11-5B2D-4F6E-9A71-0D2C6B8E4F35               | the same                                          |
// |   properties        | write (with response), notify                      | PROPERTY_WRITE or PROPERTY_NOTIFY                 |
// |   permissions       | writeable; no value, never read                    | PERMISSION_WRITE; a read is refused               |
// |   descriptor        | 2902, added by CoreBluetooth for notify            | 2902, added here, read and write                  |
// | Advertisement       | the service's UUID and, as the local name, the     | the service's UUID, connectable, no name (Android |
// |                     | token's first 8 characters (31 bytes with flags)   | advertises only the phone's own)                  |
// | Scan response       | none of the app's                                  | service data under the service's UUID: the        |
// |                     |                                                    | token's first 8 characters, for Android phones    |
// | Scan                | for the service's UUID, duplicates allowed         | a filter for the service's UUID, every match      |
// | In the background   | the app has no Bluetooth background mode, so there | the iPhone is found again, or finds this phone,   |
// |                     | it neither advertises nor scans (one that had,     | which goes on advertising, once its app is back   |
// |                     | would move the UUID to Apple's overflow area)      | in front; the overflow area is not read           |
// | Who connects        | the lower token; also whoever reads no name, or    | the same, reading a name, else the service data   |
// |                     | the same eight. Both may: two links do no harm     |                                                   |
// | After connecting    | discover the service, the characteristic, then     | ask for an MTU of 517, then the same; writes wait |
// |                     | subscribe (setNotifyValue) and say hello           | for the subscription's answer                     |
// | Out, as a central   | each piece written with response                   | WRITE_TYPE_DEFAULT, one at a time, each after the |
// |                     |                                                    | last one's answer                                 |
// | Out, as peripheral  | each piece notified to every subscriber, the rest  | notified to each subscriber, one at a time, each  |
// |                     | waiting while the system is not ready              | after onNotificationSent                          |
// | In                  | writes answered success; notifications             | the same; a write that asks is answered           |
// | A piece             | 3 bytes, then the message's bytes: [number of the message, 0…255 and round again;         |
// |                     | the piece's place, from 0; how many pieces]. At most 255 pieces, or nothing is sent     |
// | A piece's length    | min(180, each link's MTU − 3): maximumWriteValueLength(.withoutResponse) of each device  |
// |                     | written to, maximumUpdateValueLength of each subscriber; here the MTUs agreed            |
// | Putting together    | by the way it came (notified by a device, or written by one): a piece of another number |
// |                     | or count drops what was begun; whole once every place is filled, in any order            |
// | A message           | NearbyMessage, JSON in UTF-8, sent to every device linked, both ways where linked twice |
// | Acknowledgement     | none of the app's: every message about a game carries all of it (NearbyMatch)           |
// | A link lost         | forgotten, with what it had begun to say; the scan finds the device again                |

/// Bluetooth to the devices nearby that are looking for a game too, for `NearbyMatch`, the way
/// Pocket Poker's nearby tables work: every device advertises a service of Hex Chess's own and scans
/// for it, so each is a peripheral the others connect to and a central connecting to them. Nothing
/// goes over the internet, and nothing needs it.
///
/// Of two devices that see each other, the one whose token is lower connects
/// (`BluetoothWire.connects`). An iPhone advertises the token's first eight characters as its name;
/// a device that cannot read the other's, or reads the same eight, connects anyway. The second link
/// that may then make between the two does no harm, since `NearbyMatch` takes a message heard
/// twice in its stride.
///
/// A message goes in pieces small enough for any device's link (`NearbyPieces`): written to the
/// characteristic of each device this one connected to (`BluetoothCentral`), and notified to each
/// device connected to it (`BluetoothPeripheral`). It is put back together wherever it lands,
/// piece by piece, by the link it came in on (`BluetoothFraming`).
///
/// What Android asks that iOS does not:
/// - Leave, asked when the link starts (`BluetoothPermission`), as CoreBluetooth's prompt comes then.
/// - One operation at a time on each link, each after the last one's answer; the two halves keep
///   the queues.
/// - Callbacks on Binder threads: each is carried to the main thread, where the match is.
///
/// // ANDROID: an Android phone cannot advertise a name of the app's choosing, only the phone's
/// own, which would say nothing of the token (and an iPhone would compare it with its own). So
/// none is advertised: an iPhone always connects to an Android phone, and the Android phone
/// connects to the iPhone too where its own token is the lower one, as the Swift's rule has it.
/// The token goes in the scan response as service data instead, which iPhones pass over and
/// Android phones read, so that of two Android phones only one connects.
///
/// - Parameter token: advertised, to say which of two devices connects.
class BluetoothLink(private val token: String) : NearbyLink {
    override var onReceive: ((ByteArray) -> Unit)? = null
    override var onLink: (() -> Unit)? = null

    /// Never called: a device that drops out of range is heard from again, or says goodbye.
    override var onGone: ((String) -> Unit)? = null
    override var onTrouble: ((NearbyTrouble?) -> Unit)? = null

    private val context: Context = Platform.context
    private val main = Handler(Looper.getMainLooper())
    private val manager: BluetoothManager? = context.getSystemService(BluetoothManager::class.java)
    private val adapter: BluetoothAdapter? = manager?.adapter

    private var isStarted = false

    /// The radios are up: Bluetooth on, and allowed.
    private var isUp = false
    private var asking: BluetoothPermission.Request? = null
    private var stateReceiver: BroadcastReceiver? = null
    private var central: BluetoothCentral? = null
    private var peripheral: BluetoothPeripheral? = null
    private val framing = BluetoothFraming()

    /// Starts both halves. The first time, this is what has Android ask the player about Bluetooth.
    override fun start() {
        if (isStarted) return
        isStarted = true
        if (adapter == null || !context.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)) {
            report(NearbyTrouble.unsupported)
            return
        }
        asking = BluetoothPermission.ask { granted ->
            if (!isStarted) return@ask
            if (granted) begin() else report(NearbyTrouble.denied)
        }
    }

    override fun send(data: ByteArray) {
        val pieces = framing.split(data, limit = pieceLimit)
        for (piece in pieces) {
            central?.write(piece)
            peripheral?.notify(piece)
        }
    }

    override fun stop() {
        if (!isStarted) return
        isStarted = false
        asking?.cancel()
        asking = null
        stateReceiver?.let { runCatching { context.unregisterReceiver(it) } }
        stateReceiver = null
        tearDown()
    }

    // MARK: - Up and down

    /// Allowed: up now if Bluetooth is on, and whenever it comes on; down whenever it goes off.
    /// (CoreBluetooth's `centralManagerDidUpdateState`.)
    private fun begin() {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (!isStarted) return
                when (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)) {
                    BluetoothAdapter.STATE_ON -> {
                        bringUp()
                        if (isUp) report(null)
                    }
                    BluetoothAdapter.STATE_TURNING_OFF, BluetoothAdapter.STATE_OFF -> {
                        report(NearbyTrouble.off)
                        tearDown()
                    }
                }
            }
        }
        stateReceiver = receiver
        ContextCompat.registerReceiver(
            context, receiver, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED), ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        if (adapter?.isEnabled == true) {
            bringUp()
            if (isUp) report(null)
        } else {
            report(NearbyTrouble.off)
        }
    }

    private fun bringUp() {
        val adapter = adapter
        if (isUp || adapter == null) return
        isUp = true
        val peripheral = BluetoothPeripheral(
            context = context, manager = manager, adapter = adapter, token = token, main = main,
            onPiece = { piece, address -> receive(piece, BluetoothFraming.Source(BluetoothFraming.Source.Way.write, address)) },
            onLink = { onLink?.invoke() },
            onGone = { framing.forget(BluetoothFraming.Source(BluetoothFraming.Source.Way.write, it)) },
        )
        val central = BluetoothCentral(
            context = context, adapter = adapter, token = token, main = main,
            isSubscribed = { peripheral.isSubscribed(it) },
            onPiece = { piece, address ->
                receive(piece, BluetoothFraming.Source(BluetoothFraming.Source.Way.notification, address))
            },
            onLink = { onLink?.invoke() },
            onGone = { framing.forget(BluetoothFraming.Source(BluetoothFraming.Source.Way.notification, it)) },
        )
        this.peripheral = peripheral
        this.central = central
        try {
            peripheral.open()
            central.open()
        } catch (error: SecurityException) {
            // Allowed a moment ago, and not now: taken back in Settings.
            tearDown()
            report(NearbyTrouble.denied)
        }
    }

    private fun tearDown() {
        isUp = false
        central?.close()
        peripheral?.close()
        central = null
        peripheral = null
        framing.forgetAll()
    }

    // MARK: - Out and in

    /// The most every link takes in one write or notification, up to `BluetoothWire.pieceLimit`.
    private val pieceLimit: Int
        get() {
            // Only the links written to: one still connecting would cut a photo into too many pieces.
            val writes = central?.mtus ?: emptyList()
            // A subscriber whose MTU Android has not said is on the link this phone made to it,
            // if it made one; else it is taken to be the least there is.
            val notifications = peripheral?.subscribed?.map {
                peripheral?.mtu(it) ?: central?.mtu(it) ?: BluetoothWire.defaultMTU
            } ?: emptyList()
            return BluetoothWire.pieceLimit(writes + notifications)
        }

    private fun receive(piece: ByteArray, source: BluetoothFraming.Source) {
        if (!isUp) return
        framing.receive(piece, from = source)?.let { onReceive?.invoke(it) }
    }

    /// Said on the main thread after what is being done now, as CoreBluetooth says its state: never
    /// in the middle of `start()`.
    private fun report(trouble: NearbyTrouble?) {
        main.post { if (isStarted) onTrouble?.invoke(trouble) }
    }
}
