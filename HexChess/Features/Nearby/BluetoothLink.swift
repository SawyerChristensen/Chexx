import CoreBluetooth
import Foundation
import HexChessFormats

/// Bluetooth to the devices nearby that are looking for a game too, for `NearbyMatch`, the way
/// Pocket Poker's nearby tables work: every device advertises a service of Hex Chess's own and scans
/// for it, so each is a peripheral the others connect to and a central connecting to them. Nothing
/// goes over the internet, and nothing needs it.
///
/// Of two devices that see each other, the one whose token, advertised as its name, is lower
/// connects. iOS advertises no more than about eight characters of a name beside a service, so it
/// is the token's first eight; a device that cannot read the other's, or reads the same eight,
/// connects anyway. The second link that may then make between the two does no harm, since
/// `NearbyMatch` takes a message heard twice in its stride.
///
/// A message goes in pieces small enough for any device's link (`NearbyPieces`): written to the
/// characteristic of each device this one connected to, and notified to each device connected to
/// it. It is put back together wherever it lands, piece by piece, by the link it came in on.
///
/// CoreBluetooth calls a manager's delegate on the main queue when it is given no queue of its
/// own, as here: that is what lets the delegate methods below be the main actor's.
final class BluetoothLink: NSObject, NearbyLink {
    /// Hex Chess's own, so that nothing else's devices are connected to.
    static let serviceUUID = CBUUID(string: "8C3E4A10-5B2D-4F6E-9A71-0D2C6B8E4F35")
    static let characteristicUUID = CBUUID(string: "8C3E4A11-5B2D-4F6E-9A71-0D2C6B8E4F35")
    /// The longest a write or notification is cut to, where every link takes it in one go: what any
    /// device since Bluetooth 4.2 does.
    static let pieceLimit = 180
    /// How much of the token is advertised.
    static let advertisedLength = 8

    var onReceive: ((Data) -> Void)?
    var onLink: (() -> Void)?
    /// Never called: a device that drops out of range is heard from again, or says goodbye.
    var onGone: ((String) -> Void)?
    var onTrouble: ((NearbyTrouble?) -> Void)?

    private let token: String
    private var central: CBCentralManager?
    private var peripheralManager: CBPeripheralManager?
    private var characteristic: CBMutableCharacteristic?
    /// Devices this one has connected to, by identifier, with their characteristic once found.
    private var outbound: [UUID: Outbound] = [:]
    /// Devices connected to this one, subscribed to its characteristic.
    private var subscribers: [UUID: CBCentral] = [:]
    /// Notifications the peripheral could not take yet, sent as it is ready again.
    private var waiting: [Data] = []
    /// Messages coming in, by the way they come. A device connected both ways sends each message
    /// both ways, and their pieces must not mix: one way can fall a long message behind the other.
    private var assemblies: [Source: NearbyPieces.Assembly] = [:]
    private var messageNumber: UInt8 = 0

    private enum Source: Hashable {
        /// Notified by a device this one connected to.
        case notification(UUID)
        /// Written by a device connected to this one.
        case write(UUID)
    }

    private struct Outbound {
        let peripheral: CBPeripheral
        var characteristic: CBCharacteristic?
    }

    /// - Parameter token: advertised as the device's name, to say which of two devices connects.
    init(token: String) {
        self.token = token
        super.init()
    }

    func start() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: nil)
        peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
    }

    func send(_ data: Data) {
        let pieces = NearbyPieces.split(data, number: messageNumber, limit: pieceLimit)
        messageNumber &+= 1
        for piece in pieces {
            for link in outbound.values {
                guard let characteristic = link.characteristic else { continue }
                link.peripheral.writeValue(piece, for: characteristic, type: .withResponse)
            }
            if !subscribers.isEmpty { notify(piece) }
        }
    }

    func stop() {
        central?.stopScan()
        for link in outbound.values { central?.cancelPeripheralConnection(link.peripheral) }
        peripheralManager?.stopAdvertising()
        peripheralManager?.removeAllServices()
        central?.delegate = nil
        peripheralManager?.delegate = nil
        central = nil
        peripheralManager = nil
        characteristic = nil
        outbound = [:]
        subscribers = [:]
        waiting = []
        assemblies = [:]
    }

    // MARK: - Out and in

    /// The most every link takes in one write or notification, up to `pieceLimit`.
    private var pieceLimit: Int {
        // Only the links written to: one still connecting would cut a photo into too many pieces.
        let writes = outbound.values.filter { $0.characteristic != nil }
            .map { $0.peripheral.maximumWriteValueLength(for: .withoutResponse) }
        let notifications = subscribers.values.map(\.maximumUpdateValueLength)
        return (writes + notifications).reduce(Self.pieceLimit, min)
    }

    /// To every device subscribed, in order: once one notification has to wait, the rest wait
    /// behind it.
    private func notify(_ piece: Data) {
        waiting.append(piece)
        sendWaiting()
    }

    private func sendWaiting() {
        guard let peripheralManager, let characteristic else { return waiting = [] }
        while let piece = waiting.first {
            guard peripheralManager.updateValue(piece, for: characteristic, onSubscribedCentrals: nil) else { return }
            waiting.removeFirst()
        }
    }

    private func receive(_ piece: Data, from source: Source) {
        if let message = assemblies[source, default: NearbyPieces.Assembly()].add(piece) {
            onReceive?(message)
        }
    }

    private func report(_ state: CBManagerState) {
        switch state {
        case .poweredOn: onTrouble?(nil)
        case .poweredOff: onTrouble?(.off)
        case .unauthorized: onTrouble?(.denied)
        case .unsupported: onTrouble?(.unsupported)
        case .unknown, .resetting: break
        @unknown default: break
        }
    }
}

// MARK: - As a central

extension BluetoothLink: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        report(central.state)
        guard central.state == .poweredOn else {
            outbound = [:]
            return
        }
        // Duplicates on: a device that drops out and comes back is seen again.
        central.scanForPeripherals(
            withServices: [Self.serviceUUID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any], rssi RSSI: NSNumber
    ) {
        guard outbound[peripheral.identifier] == nil else { return }
        // The lower token connects; the other waits to be connected to.
        if let theirs = advertisementData[CBAdvertisementDataLocalNameKey] as? String, !theirs.isEmpty,
           theirs < String(token.prefix(theirs.count)) { return }
        outbound[peripheral.identifier] = Outbound(peripheral: peripheral)
        peripheral.delegate = self
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        outbound[peripheral.identifier] = nil
    }

    func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?
    ) {
        outbound[peripheral.identifier] = nil
        assemblies[.notification(peripheral.identifier)] = nil
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
            return central?.cancelPeripheralConnection(peripheral) ?? ()
        }
        peripheral.discoverCharacteristics([Self.characteristicUUID], for: service)
    }

    func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?
    ) {
        guard let characteristic = service.characteristics?.first(where: { $0.uuid == Self.characteristicUUID })
        else {
            return central?.cancelPeripheralConnection(peripheral) ?? ()
        }
        outbound[peripheral.identifier]?.characteristic = characteristic
        peripheral.setNotifyValue(true, for: characteristic)
        onLink?()
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?
    ) {
        guard let piece = characteristic.value else { return }
        receive(piece, from: .notification(peripheral.identifier))
    }
}

// MARK: - As a peripheral

extension BluetoothLink: CBPeripheralManagerDelegate {
    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        report(peripheral.state)
        guard peripheral.state == .poweredOn, characteristic == nil else { return }
        let characteristic = CBMutableCharacteristic(
            type: Self.characteristicUUID, properties: [.write, .notify], value: nil, permissions: [.writeable])
        let service = CBMutableService(type: Self.serviceUUID, primary: true)
        service.characteristics = [characteristic]
        self.characteristic = characteristic
        peripheral.add(service)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        guard error == nil else { return }
        peripheral.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [Self.serviceUUID],
            CBAdvertisementDataLocalNameKey: String(token.prefix(Self.advertisedLength)),
        ])
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic
    ) {
        subscribers[central.identifier] = central
        onLink?()
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic
    ) {
        subscribers[central.identifier] = nil
        assemblies[.write(central.identifier)] = nil
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            if let piece = request.value { receive(piece, from: .write(request.central.identifier)) }
        }
        if let first = requests.first { peripheral.respond(to: first, withResult: .success) }
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        sendWaiting()
    }
}
