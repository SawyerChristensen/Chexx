@file:SuppressLint("MissingPermission")

package com.owlorchard.hexchess

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.ParcelUuid
import android.os.SystemClock
import android.util.Log
import java.util.UUID

/// `BluetoothLink` as a central (the Swift's `CBCentralManagerDelegate` half, which is in
/// `BluetoothLink.swift`): scans for Hex Chess's service, connects to the devices it should
/// (`BluetoothWire.connects`), subscribes to each one's characteristic and writes the pieces to it.
///
/// What Android asks that iOS does not: one operation at a time on each link. Connect, a larger
/// MTU, the service, then the subscription (the client characteristic configuration descriptor),
/// each after the last one's answer; then the writes, each after the last one's
/// `onCharacteristicWrite`. A link that fails is left alone a moment, and the scan, which goes on
/// reporting the device, brings it back.
///
/// Main thread only; Android's callbacks are carried there.
internal class BluetoothCentral(
    private val context: Context,
    private val adapter: BluetoothAdapter,
    private val token: String,
    private val main: Handler,
    /// Whether the device at this address is connected to this one and subscribed.
    private val isSubscribed: (String) -> Boolean,
    /// A piece notified by the device at the address.
    private val onPiece: (ByteArray, String) -> Unit,
    private val onLink: () -> Unit,
    /// The link to the device at the address is gone.
    private val onGone: (String) -> Unit,
) {
    /// Devices this one has connected to, by address, with their characteristic once subscribed to.
    private val outbound = mutableMapOf<String, Outbound>()

    /// Devices whose link just failed, and until when they are left alone (`SystemClock` ms).
    private val resting = mutableMapOf<String, Long>()
    private var isOpen = false
    private var isScanning = false
    private var rescan: Runnable? = null

    private class Outbound(val device: BluetoothDevice) {
        var gatt: BluetoothGatt? = null

        /// Found, and being subscribed to; then, subscribed, the link is up.
        var found: BluetoothGattCharacteristic? = null
        var characteristic: BluetoothGattCharacteristic? = null
        var mtu = BluetoothWire.defaultMTU
        var discovering = false
        val queue = ArrayDeque<ByteArray>()
        var writing = false
        var busyTries = 0
        var watchdog: Runnable? = null
    }

    /// The MTU of each link written to.
    val mtus: List<Int> get() = outbound.values.filter { it.characteristic != null }.map { it.mtu }

    fun mtu(address: String): Int? = outbound[address]?.takeIf { it.gatt != null }?.mtu

    fun open() {
        isOpen = true
        startScanning()
    }

    fun close() {
        isOpen = false
        rescan?.let { main.removeCallbacks(it) }
        rescan = null
        runCatching { if (isScanning) adapter.bluetoothLeScanner?.stopScan(scanCallback) }
        isScanning = false
        for (address in outbound.keys.toList()) drop(address, rest = false)
        resting.clear()
    }

    /// To every device this one connected to, in order.
    fun write(piece: ByteArray) {
        for ((address, link) in outbound) {
            if (link.characteristic == null) continue
            link.queue.addLast(piece)
            // A link that has stopped taking writes is not let pile them up.
            while (link.queue.size > maxQueued) link.queue.removeFirst()
            pump(address)
        }
    }

    /// The next write on a link, once the last is through. With a response, as the iPhone's
    /// characteristic takes no other kind.
    private fun pump(address: String) {
        val link = outbound[address] ?: return
        val gatt = link.gatt ?: return
        val characteristic = link.characteristic ?: return
        if (link.writing) return
        val piece = link.queue.removeFirstOrNull() ?: return
        val sent = runCatching {
            if (Build.VERSION.SDK_INT >= 33) {
                gatt.writeCharacteristic(characteristic, piece, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT) ==
                    BluetoothStatusCodes.SUCCESS
            } else {
                @Suppress("DEPRECATION")
                characteristic.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                @Suppress("DEPRECATION")
                characteristic.value = piece
                @Suppress("DEPRECATION")
                gatt.writeCharacteristic(characteristic)
            }
        }.getOrDefault(false)
        if (!sent) {
            // Busy: the same write again in a moment, a few times.
            link.busyTries += 1
            if (link.busyTries <= maxBusyTries) link.queue.addFirst(piece) else link.busyTries = 0
            main.postDelayed({ pump(address) }, busyRetry)
            return
        }
        link.busyTries = 0
        link.writing = true
        link.watchdog = after(writeTimeout) {
            link.writing = false
            pump(address)
        }
    }

    // MARK: - Finding

    private fun startScanning() {
        val scanner = adapter.bluetoothLeScanner ?: return
        val filters = listOf(ScanFilter.Builder().setServiceUuid(ParcelUuid(serviceID)).build())
        // Every match, over and over: a device that drops out and comes back is seen again.
        val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
        scanner.startScan(filters, settings, scanCallback)
        isScanning = true
        // Android quietly stops reporting from a scan left running half an hour.
        rescan?.let { main.removeCallbacks(it) }
        rescan = after(rescanAfter) {
            runCatching { adapter.bluetoothLeScanner?.stopScan(scanCallback) }
            isScanning = false
            if (isOpen) runCatching { startScanning() }
        }
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            main.post { found(result) }
        }

        override fun onBatchScanResults(results: MutableList<ScanResult>) {
            main.post { for (result in results) found(result) }
        }

        override fun onScanFailed(errorCode: Int) {
            main.post {
                Log.w(tag, "Could not scan for devices nearby: $errorCode")
                isScanning = false
                // Again in a while: not sooner, since Android refuses a scan started too often.
                after(scanRetry) { if (isOpen && !isScanning) runCatching { startScanning() } }
            }
        }
    }

    /// A device advertising the service: connected to, unless it is already, either way, or its
    /// token says it is the one to connect.
    private fun found(result: ScanResult) {
        val device = result.device
        val address = device.address
        if (!isOpen || outbound[address] != null) return
        // Connected to this one and subscribed: that link carries both ways already.
        if (isSubscribed(address)) return
        val until = resting[address]
        if (until != null && until > SystemClock.elapsedRealtime()) return
        resting.remove(address)
        // The lower token connects; the other waits to be connected to. An iPhone's is its name,
        // an Android phone's the service's data.
        val record = result.scanRecord
        val theirs = record?.deviceName?.takeIf { it.isNotEmpty() }
            ?: record?.getServiceData(ParcelUuid(serviceID))?.toString(Charsets.UTF_8)
        if (!BluetoothWire.connects(token, theirs = theirs)) return
        val link = Outbound(device)
        outbound[address] = link
        link.gatt = runCatching {
            device.connectGatt(context, false, gattCallback(address), BluetoothDevice.TRANSPORT_LE)
        }.getOrNull()
        if (link.gatt == null) {
            drop(address, rest = true)
            return
        }
        link.watchdog = after(setupTimeout) { drop(address, rest = true) }
    }

    /// A link gone: closed, and, if it failed, left alone a moment before the scan brings it back.
    private fun drop(address: String, rest: Boolean) {
        val link = outbound.remove(address) ?: return
        link.watchdog?.let { main.removeCallbacks(it) }
        link.gatt?.let { gatt ->
            runCatching { gatt.disconnect() }
            runCatching { gatt.close() }
        }
        if (rest) resting[address] = SystemClock.elapsedRealtime() + restAfterFailure
        onGone(address)
    }

    // MARK: - A link

    /// The callbacks of the link to `address`, carried to the main thread, and let go if the link
    /// has gone.
    private fun gattCallback(address: String) = object : BluetoothGattCallback() {
        fun live(gatt: BluetoothGatt, then: (Outbound) -> Unit) {
            main.post {
                val link = outbound[address]
                if (link == null || link.gatt !== gatt) {
                    runCatching { gatt.close() }
                    return@post
                }
                then(link)
            }
        }

        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) = live(gatt) { link ->
            if (status != BluetoothGatt.GATT_SUCCESS || newState != BluetoothProfile.STATE_CONNECTED) {
                drop(address, rest = status != BluetoothGatt.GATT_SUCCESS || link.characteristic == null)
                return@live
            }
            // Pieces as long as any device's link takes: more than the 23 bytes a link starts at.
            if (!runCatching { gatt.requestMtu(BluetoothWire.requestedMTU) }.getOrDefault(false)) {
                discover(gatt, link, address)
            } else {
                // A device that never answers is gone on with at what the link has.
                after(mtuTimeout) { if (outbound[address] === link) discover(gatt, link, address) }
            }
        }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) = live(gatt) { link ->
            if (status == BluetoothGatt.GATT_SUCCESS) link.mtu = mtu
            discover(gatt, link, address)
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) = live(gatt) { link ->
            val characteristic = gatt.getService(serviceID)?.getCharacteristic(characteristicID)
            val descriptor = characteristic?.getDescriptor(configurationID)
            if (status != BluetoothGatt.GATT_SUCCESS || characteristic == null || descriptor == null) {
                drop(address, rest = true)
                return@live
            }
            link.found = characteristic
            val subscribing = runCatching {
                gatt.setCharacteristicNotification(characteristic, true) && if (Build.VERSION.SDK_INT >= 33) {
                    gatt.writeDescriptor(descriptor, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE) ==
                        BluetoothStatusCodes.SUCCESS
                } else {
                    @Suppress("DEPRECATION")
                    descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    @Suppress("DEPRECATION")
                    gatt.writeDescriptor(descriptor)
                }
            }.getOrDefault(false)
            if (!subscribing) drop(address, rest = true)
        }

        override fun onDescriptorWrite(gatt: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) =
            live(gatt) { link ->
                if (status != BluetoothGatt.GATT_SUCCESS || link.found == null) {
                    drop(address, rest = true)
                    return@live
                }
                link.watchdog?.let { main.removeCallbacks(it) }
                link.watchdog = null
                link.characteristic = link.found
                onLink()
                pump(address)
            }

        override fun onCharacteristicChanged(
            gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray,
        ) {
            if (characteristic.uuid != characteristicID) return
            live(gatt) { onPiece(value, address) }
        }

        @Deprecated("Android 12 and older's")
        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            if (Build.VERSION.SDK_INT >= 33 || characteristic.uuid != characteristicID) return
            // Read here: the characteristic's value is the next one's by the time the main thread runs.
            @Suppress("DEPRECATION")
            val value = characteristic.value?.copyOf() ?: return
            live(gatt) { onPiece(value, address) }
        }

        override fun onCharacteristicWrite(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) =
            live(gatt) { link ->
                link.watchdog?.let { main.removeCallbacks(it) }
                link.watchdog = null
                link.writing = false
                pump(address)
            }
    }

    /// Once for a link, after the MTU: what comes of the MTU later is only the new number.
    private fun discover(gatt: BluetoothGatt, link: Outbound, address: String) {
        if (link.discovering) return
        link.discovering = true
        if (!runCatching { gatt.discoverServices() }.getOrDefault(false)) drop(address, rest = true)
    }

    private fun after(milliseconds: Long, then: () -> Unit): Runnable {
        val runnable = Runnable { then() }
        main.postDelayed(runnable, milliseconds)
        return runnable
    }

    private companion object {
        const val tag = "BluetoothLink"
        val serviceID: UUID = UUID.fromString(BluetoothWire.serviceUUID)
        val characteristicID: UUID = UUID.fromString(BluetoothWire.characteristicUUID)
        val configurationID: UUID = UUID.fromString(BluetoothWire.configurationUUID)

        /// Connecting, the MTU, the service and the subscription, all of it: longer, and it is let go.
        const val setupTimeout = 10_000L
        const val mtuTimeout = 3_000L

        /// A write whose answer never comes is taken to be through after this.
        const val writeTimeout = 1_000L
        const val busyRetry = 20L
        const val maxBusyTries = 25
        const val restAfterFailure = 2_000L

        /// The pieces a link holds before letting the oldest go: two photos' worth at the least MTU.
        const val maxQueued = 600
        const val rescanAfter = 20 * 60_000L
        const val scanRetry = 10_000L
    }
}
