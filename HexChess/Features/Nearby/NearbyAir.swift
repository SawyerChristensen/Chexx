import Foundation

/// Devices in one room, in memory: what each says reaches every other one that has started, a
/// moment later, in the order it was said. For the tests, and for UI tests, where someone in the
/// room is always looking too (`NearbyLobby.pretend`).
@MainActor
final class NearbyAir {
    private var links: [AirLink] = []
    private var deliveries: [() -> Void] = []
    private var isDelivering = false

    func link() -> AirLink {
        let link = AirLink(air: self)
        links.append(link)
        return link
    }

    /// Every delivery so far has arrived, and every reply to it, and so on.
    func settle() async {
        while isDelivering || !deliveries.isEmpty { await Task.yield() }
    }

    fileprivate func joined(_ newcomer: AirLink) {
        for link in links where link !== newcomer && link.isOn {
            later { link.onLink?() }
            later { newcomer.onLink?() }
        }
    }

    fileprivate func say(_ data: Data, from speaker: AirLink) {
        for link in links where link !== speaker && link.isOn {
            later { if link.isOn { link.onReceive?(data) } }
        }
    }

    /// In order, each after whatever was said before it.
    private func later(_ delivery: @escaping () -> Void) {
        deliveries.append(delivery)
        guard !isDelivering else { return }
        isDelivering = true
        Task {
            while !deliveries.isEmpty {
                deliveries.removeFirst()()
                await Task.yield()
            }
            isDelivering = false
        }
    }
}

/// One device's way into a `NearbyAir`.
@MainActor
final class AirLink: NearbyLink {
    var onReceive: ((Data) -> Void)?
    var onLink: (() -> Void)?
    var onGone: ((String) -> Void)?
    var onTrouble: ((NearbyTrouble?) -> Void)?
    fileprivate(set) var isOn = false
    private weak var air: NearbyAir?

    fileprivate init(air: NearbyAir) {
        self.air = air
    }

    func start() {
        guard !isOn else { return }
        isOn = true
        air?.joined(self)
    }

    func send(_ data: Data) {
        guard isOn else { return }
        air?.say(data, from: self)
    }

    func stop() {
        isOn = false
    }
}
