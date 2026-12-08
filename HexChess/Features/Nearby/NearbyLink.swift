import Foundation

/// The devices nearby that are looking for a game too, as `NearbyMatch` hears and talks to them:
/// over Bluetooth (`BluetoothLink`), over a FaceTime call (`SharePlayLink`), or in memory
/// (`NearbyAir`) for the tests and UI tests.
///
/// What is sent reaches every device in reach, and may arrive twice; a device a link drops may
/// come back. `NearbyMatch` says everything so that neither matters.
@MainActor
protocol NearbyLink: AnyObject {
    /// A whole message from a device in reach.
    var onReceive: ((Data) -> Void)? { get set }
    /// A device has come into reach, or back into it: time to say who is here.
    var onLink: (() -> Void)? { get set }
    /// The device with this token has gone from reach, where the link can tell: a FaceTime call
    /// knows who is on it, Bluetooth does not say. It may yet come back.
    var onGone: ((String) -> Void)? { get set }
    /// Why the link cannot work, or nil once it can again.
    var onTrouble: ((NearbyTrouble?) -> Void)? { get set }

    func start()
    /// To every device in reach.
    func send(_ data: Data)
    func stop()
}

/// Why a device cannot play nearby.
enum NearbyTrouble: Equatable {
    /// Bluetooth is turned off.
    case off
    /// The person has not allowed Hex Chess to use Bluetooth.
    case denied
    /// This device has no Bluetooth that can do it, as the simulator has none.
    case unsupported
    /// The link is over for good: the FaceTime call ended, or this device left SharePlay.
    case ended
}
