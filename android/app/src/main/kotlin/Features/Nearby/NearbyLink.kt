package com.owlorchard.hexchess

/// The devices nearby that are looking for a game too, as `NearbyMatch` hears and talks to them:
/// over Bluetooth (`BluetoothLink`), or in memory (`NearbyAir`) for the tests and UI tests. (The
/// iPhone has a third, over a FaceTime call, `SharePlayLink`, which Android has not.)
///
/// What is sent reaches every device in reach, and may arrive twice; a device a link drops may
/// come back. `NearbyMatch` says everything so that neither matters.
///
/// Everything here is called on the main thread, as the Swift's is `@MainActor`.
interface NearbyLink {
    /// A whole message from a device in reach.
    var onReceive: ((ByteArray) -> Unit)?

    /// A device has come into reach, or back into it: time to say who is here.
    var onLink: (() -> Unit)?

    /// The device with this token has gone from reach, where the link can tell: a FaceTime call
    /// knows who is on it, Bluetooth does not say. It may yet come back.
    var onGone: ((String) -> Unit)?

    /// Why the link cannot work, or nil once it can again.
    var onTrouble: ((NearbyTrouble?) -> Unit)?

    fun start()

    /// To every device in reach.
    fun send(data: ByteArray)

    fun stop()
}

/// Why a device cannot play nearby.
enum class NearbyTrouble {
    /// Bluetooth is turned off.
    off,

    /// The person has not allowed Hex Chess to use Bluetooth.
    denied,

    /// This device has no Bluetooth that can do it, as an emulator may have none.
    unsupported,

    /// The link is over for good: the FaceTime call ended, or this device left SharePlay.
    ended,
}
