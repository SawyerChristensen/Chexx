import Foundation
import HexChessCore
import Observation

/// Where games nearby begin: Join › Bluetooth asks it for a `NearbyMatch` that is looking.
///
/// `AppComposition` chooses the link: Bluetooth, or under UI test, which has none, a room in memory
/// where someone else is always looking (`pretend()`).
@MainActor
@Observable
final class NearbyLobby {
    @ObservationIgnored private let makeLink: (_ token: String) -> any NearbyLink
    @ObservationIgnored private let name: () -> String?
    @ObservationIgnored private let photo: () -> Data?
    @ObservationIgnored private let defaults: UserDefaults

    /// - Parameters:
    ///   - makeLink: a link advertising the token it is given, if it advertises at all.
    ///   - name: the name this player goes by, if any, for the other player to see.
    ///   - photo: this player's photo as it is sent (`NearbyPhoto`), if any.
    init(
        makeLink: @escaping (_ token: String) -> any NearbyLink, name: @escaping () -> String?,
        photo: @escaping () -> Data? = { nil }, defaults: UserDefaults = .standard
    ) {
        self.makeLink = makeLink
        self.name = name
        self.photo = photo
        self.defaults = defaults
    }

    /// Over Bluetooth, under the name the player signed in with, and with their profile's picture.
    static func bluetooth(account: Account) -> NearbyLobby {
        NearbyLobby(
            makeLink: { BluetoothLink(token: $0) },
            name: { [weak account] in account.flatMap(Self.name(of:)) },
            photo: { [weak account] in account?.nearbyPhoto })
    }

    /// The name another player is shown for `account`'s player, if they have signed in with one,
    /// ending in their flag: the hello carries no country of its own (`Country.name`).
    static func name(of account: Account) -> String? {
        guard account.isLoggedIn, !account.displayName.isEmpty else { return nil }
        return Country.name(account.displayName, withFlagOf: account.country)
    }

    /// In memory, with someone else always looking in the same room, who plays Black and never
    /// moves: for UI tests, which have no Bluetooth.
    static func pretend() -> NearbyLobby {
        let room = PretendRoom()
        return NearbyLobby(makeLink: room.link(for:), name: { nil })
    }

    /// A match that has started looking for someone.
    func search() -> NearbyMatch {
        let token = NearbyMatch.newToken()
        let match = NearbyMatch(
            token: token, name: name(), photo: photo(), variant: VariantPicker.chosen(in: defaults),
            link: makeLink(token))
        match.start()
        return match
    }
}

/// The room `NearbyLobby.pretend()` looks in. The highest token there is, so the other player is
/// always Black.
@MainActor
private final class PretendRoom {
    static let name = "Ada"
    /// Kept here: a link holds its air only weakly.
    private var air: NearbyAir?
    private var other: NearbyMatch?

    func link(for token: String) -> any NearbyLink {
        other?.leave()
        let air = NearbyAir()
        let other = NearbyMatch(
            token: String(repeating: "f", count: 16), name: Self.name,
            photo: AppEnvironment.madeUpAvatar(initial: Self.name.prefix(1), hue: 0.6), variant: .glinski,
            link: air.link())
        other.start()
        self.air = air
        self.other = other
        return air.link()
    }
}
