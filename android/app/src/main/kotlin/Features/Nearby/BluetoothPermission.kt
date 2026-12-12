package com.owlorchard.hexchess

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat

/// Android's leave to use Bluetooth, asked when Join › Bluetooth is pressed (`BluetoothLink.start`),
/// as CoreBluetooth asks the first time an iPhone's link starts. No Swift original: iOS asks by
/// itself.
///
/// Nearby devices from Android 12 (scan, advertise and connect, which never finds where the phone
/// is); location on Android 10 and 11, which ask it of anything that scans for Bluetooth devices.
/// The manifest names them all.
object BluetoothPermission {
    /// An asking that has not been answered yet, for whoever asked to give up on.
    class Request internal constructor() {
        internal var launcher: ActivityResultLauncher<Array<String>>? = null

        /// Whoever asked no longer wants the answer, and is not given it.
        fun cancel() {
            launcher?.unregister()
            launcher = null
        }
    }

    /// How many times it has been asked: each asking has a name of its own in the activity's
    /// registry, so that one given up on does not take the next one's answer with it.
    private var askings = 0

    val needed: List<String>
        get() = if (Build.VERSION.SDK_INT >= 31) {
            listOf(
                Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_ADVERTISE,
                Manifest.permission.BLUETOOTH_CONNECT,
            )
        } else {
            // BLUETOOTH and BLUETOOTH_ADMIN come with the app.
            listOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }

    val missing: List<String>
        get() = needed.filter {
            ContextCompat.checkSelfPermission(Platform.context, it) != PackageManager.PERMISSION_GRANTED
        }

    val isGranted: Boolean get() = missing.isEmpty()

    /// Asks for whatever is missing, with Android's own prompt, and answers whether all of it is
    /// now allowed. At once, before this returns, where nothing is missing, and where there is no
    /// window to ask from; nearly at once where Android will not ask again (refused twice: only
    /// Settings changes it then).
    ///
    /// Main thread only.
    ///
    /// - Returns: the asking, to give up on, where the answer is still to come.
    fun ask(answer: (Boolean) -> Unit): Request? {
        val missing = missing
        if (missing.isEmpty()) {
            answer(true)
            return null
        }
        val activity = Platform.currentActivity ?: run {
            answer(false)
            return null
        }
        askings += 1
        val request = Request()
        val launcher = activity.activityResultRegistry.register(
            "BluetoothPermission.$askings", ActivityResultContracts.RequestMultiplePermissions(),
        ) {
            request.cancel()
            answer(isGranted)
        }
        request.launcher = launcher
        launcher.launch(missing.toTypedArray())
        return request
    }
}
