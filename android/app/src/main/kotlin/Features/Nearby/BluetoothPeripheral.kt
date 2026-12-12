@file:SuppressLint("MissingPermission")

package com.owlorchard.hexchess

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.ParcelUuid
import android.util.Log
import java.util.UUID

/// `BluetoothLink` as a peripheral (the Swift's `CBPeripheralManagerDelegate` half, which is in
/// `BluetoothLink.swift`): a GATT server with Hex Chess's service, advertised, whose one
/// characteristic the devices that connect write their pieces to and subscribe to for this one's.
///
/// What Android asks that iOS does not: the subscription's descriptor is the app's to add and to
/// answer; a write that asks for an answer is given one (`sendResponse`); and notifications go one
/// at a time, to each subscriber in turn, each after the last one's `onNotificationSent`, which is
/// what CoreBluetooth's `updateValue` returning false and `peripheralManagerIsReady` say on iOS.
///
/// Main thread only; Android's callbacks are carried there.
internal class BluetoothPeripheral(
    private val context: Context,
    private val manager: BluetoothManager?,
    private val adapter: BluetoothAdapter,
    private val token: String,
    private val main: Handler,
    /// A piece written by the device at the address.
    private val onPiece: (ByteArray, String) -> Unit,
    private val onLink: () -> Unit,
    /// The device at the address has unsubscribed, or gone.
    private val onGone: (String) -> Unit,
) {
    private var isOpen = false
    private var server: BluetoothGattServer? = null
    private var characteristic: BluetoothGattCharacteristic? = null
    private var isAdvertising = false

    /// Devices connected to this one, subscribed to its characteristic, and the MTU of each device
    /// connected, once Android has said it.
    private val subscribers = mutableMapOf<String, BluetoothDevice>()
    private val mtus = mutableMapOf<String, Int>()

    /// Long writes coming in, in parts (`onExecuteWrite` puts them together). No phone sends one:
    /// a piece fits its link.
    private val prepared = mutableMapOf<String, ByteArray>()

    /// Notifications the server could not take yet, each for one subscriber, sent as it is ready
    /// again: in order, so that once one has to wait, the rest wait behind it.
    private val waiting = ArrayDeque<Pair<String, ByteArray>>()
    private var awaitingSent: Runnable? = null
    private var busyTries = 0

    val subscribed: Set<String> get() = subscribers.keys

    fun isSubscribed(address: String): Boolean = subscribers.containsKey(address)

    fun mtu(address: String): Int? = mtus[address]

    fun open() {
        isOpen = true
        val server = manager?.openGattServer(context, serverCallback) ?: run {
            Log.w(tag, "Could not open the GATT server: connecting out only")
            return
        }
        this.server = server
        val characteristic = BluetoothGattCharacteristic(
            characteristicID,
            BluetoothGattCharacteristic.PROPERTY_WRITE or BluetoothGattCharacteristic.PROPERTY_NOTIFY,
            BluetoothGattCharacteristic.PERMISSION_WRITE,
        )
        characteristic.addDescriptor(
            BluetoothGattDescriptor(
                configurationID, BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE,
            ),
        )
        val service = BluetoothGattService(serviceID, BluetoothGattService.SERVICE_TYPE_PRIMARY)
        service.addCharacteristic(characteristic)
        this.characteristic = characteristic
        // Advertised once it is added (`onServiceAdded`), as the Swift's `didAdd`.
        server.addService(service)
    }

    fun close() {
        isOpen = false
        runCatching { if (isAdvertising) adapter.bluetoothLeAdvertiser?.stopAdvertising(advertiseCallback) }
        isAdvertising = false
        server?.let {
            runCatching { it.clearServices() }
            runCatching { it.close() }
        }
        server = null
        characteristic = null
        subscribers.clear()
        mtus.clear()
        prepared.clear()
        waiting.clear()
        awaitingSent?.let { main.removeCallbacks(it) }
        awaitingSent = null
    }

    /// To every device subscribed, in order.
    fun notify(piece: ByteArray) {
        if (server == null || characteristic == null || subscribers.isEmpty()) return
        for (address in subscribers.keys) waiting.addLast(Pair(address, piece))
        while (waiting.size > maxQueued) waiting.removeFirst()
        sendWaiting()
    }

    /// The next notification, once the last is sent.
    private fun sendWaiting() {
        if (awaitingSent != null) return
        val server = server ?: return waiting.clear()
        val characteristic = characteristic ?: return waiting.clear()
        while (true) {
            val (address, piece) = waiting.firstOrNull() ?: return
            val device = subscribers[address]
            if (device == null) {
                waiting.removeFirst()
                continue
            }
            val sent = runCatching {
                if (Build.VERSION.SDK_INT >= 33) {
                    server.notifyCharacteristicChanged(device, characteristic, false, piece) == BluetoothStatusCodes.SUCCESS
                } else {
                    @Suppress("DEPRECATION")
                    characteristic.value = piece
                    @Suppress("DEPRECATION")
                    server.notifyCharacteristicChanged(device, characteristic, false)
                }
            }.getOrDefault(false)
            if (!sent) {
                // Busy: the same one again in a moment, a few times.
                busyTries += 1
                if (busyTries > maxBusyTries) {
                    busyTries = 0
                    waiting.removeFirst()
                    continue
                }
                awaitingSent = after(busyRetry) {
                    awaitingSent = null
                    sendWaiting()
                }
                return
            }
            busyTries = 0
            waiting.removeFirst()
            awaitingSent = after(sentTimeout) {
                awaitingSent = null
                sendWaiting()
            }
            return
        }
    }

    // MARK: - Advertising

    /// The service, and no name: Android would advertise the phone's own, which an iPhone would
    /// take for a token. What an iPhone advertises as its name, the token's first eight
    /// characters, goes in the scan response as the service's data, for Android phones.
    private fun advertise() {
        val advertiser = adapter.bluetoothLeAdvertiser ?: run {
            // A phone that cannot advertise still connects out to those that do.
            Log.w(tag, "This phone cannot advertise: connecting out only")
            return
        }
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .setConnectable(true)
            .setTimeout(0)
            .build()
        val data = AdvertiseData.Builder()
            .addServiceUuid(ParcelUuid(serviceID))
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .build()
        val response = AdvertiseData.Builder()
            .addServiceData(ParcelUuid(serviceID), BluetoothWire.advertised(token).toByteArray(Charsets.UTF_8))
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .build()
        advertiser.startAdvertising(settings, data, response, advertiseCallback)
        isAdvertising = true
    }

    private val advertiseCallback = object : AdvertiseCallback() {
        override fun onStartFailure(errorCode: Int) {
            main.post {
                Log.w(tag, "Could not advertise: $errorCode")
                isAdvertising = false
            }
        }
    }

    // MARK: - The server

    private val serverCallback = object : BluetoothGattServerCallback() {
        override fun onServiceAdded(status: Int, service: BluetoothGattService) {
            main.post {
                if (!isOpen) return@post
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    Log.w(tag, "Could not add the service: $status")
                    return@post
                }
                runCatching { advertise() }
            }
        }

        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) {
            main.post {
                if (newState != BluetoothProfile.STATE_DISCONNECTED) return@post
                val address = device.address
                mtus.remove(address)
                prepared.remove(address)
                subscribers.remove(address)
                onGone(address)
            }
        }

        override fun onMtuChanged(device: BluetoothDevice, mtu: Int) {
            main.post { if (isOpen) mtus[device.address] = mtu }
        }

        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice, requestId: Int, characteristic: BluetoothGattCharacteristic, preparedWrite: Boolean,
            responseNeeded: Boolean, offset: Int, value: ByteArray?,
        ) {
            main.post {
                val address = device.address
                if (characteristic.uuid == characteristicID && value != null) {
                    if (preparedWrite) {
                        val held = prepared[address] ?: ByteArray(0)
                        val whole = if (held.size < offset + value.size) held.copyOf(offset + value.size) else held
                        value.copyInto(whole, destinationOffset = offset)
                        prepared[address] = whole
                    } else if (isOpen) {
                        onPiece(value, address)
                    }
                }
                // The iPhone's writes ask for an answer, as this phone's do.
                if (responseNeeded) {
                    runCatching { server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value) }
                }
            }
        }

        override fun onExecuteWrite(device: BluetoothDevice, requestId: Int, execute: Boolean) {
            main.post {
                val whole = prepared.remove(device.address)
                if (execute && whole != null && isOpen) onPiece(whole, device.address)
                runCatching { server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null) }
            }
        }

        override fun onDescriptorWriteRequest(
            device: BluetoothDevice, requestId: Int, descriptor: BluetoothGattDescriptor, preparedWrite: Boolean,
            responseNeeded: Boolean, offset: Int, value: ByteArray?,
        ) {
            main.post {
                val address = device.address
                if (isOpen && descriptor.uuid == configurationID && value != null) {
                    val on = value.contentEquals(BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE) ||
                        value.contentEquals(BluetoothGattDescriptor.ENABLE_INDICATION_VALUE)
                    if (on) {
                        subscribers[address] = device
                        onLink()
                    } else if (subscribers.remove(address) != null) {
                        onGone(address)
                    }
                }
                if (responseNeeded) {
                    runCatching { server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value) }
                }
            }
        }

        override fun onDescriptorReadRequest(
            device: BluetoothDevice, requestId: Int, offset: Int, descriptor: BluetoothGattDescriptor,
        ) {
            main.post {
                val value = if (subscribers[device.address] != null) {
                    BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                } else {
                    BluetoothGattDescriptor.DISABLE_NOTIFICATION_VALUE
                }
                runCatching { server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, value) }
            }
        }

        override fun onCharacteristicReadRequest(
            device: BluetoothDevice, requestId: Int, offset: Int, characteristic: BluetoothGattCharacteristic,
        ) {
            main.post {
                runCatching { server?.sendResponse(device, requestId, BluetoothGatt.GATT_READ_NOT_PERMITTED, 0, null) }
            }
        }

        override fun onNotificationSent(device: BluetoothDevice, status: Int) {
            main.post {
                awaitingSent?.let { main.removeCallbacks(it) }
                awaitingSent = null
                sendWaiting()
            }
        }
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

        /// A notification whose `onNotificationSent` never comes is taken to be sent after this.
        const val sentTimeout = 1_000L
        const val busyRetry = 20L
        const val maxBusyTries = 25

        /// The notifications held before letting the oldest go.
        const val maxQueued = 1200
    }
}
