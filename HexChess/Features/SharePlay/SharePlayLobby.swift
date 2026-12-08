import Foundation
import HexChessCore
import Observation

/// SharePlay for the app: whether the player is on a FaceTime call, when the main menu offers
/// SharePlay, and the call's game from its start until the other player is in it.
///
/// One press starts a game; everyone else on the call gets FaceTime's own Join, which opens the app
/// straight to it. The game is a `NearbyMatch` over the call (`SharePlayLink`): no code, server or
/// account. `HomeView` shows the Play tab's SharePlay page while it looks for the other player, and
/// the board as soon as the two are paired, whatever was on screen before.
@MainActor
@Observable
final class SharePlayLobby {
    /// There is a FaceTime call a game can be played over.
    private(set) var isOnCall = false
    /// The call's game, come in and still looking for the other player. Gone once the board takes
    /// it (`take()`).
    private(set) var match: NearbyMatch?
    /// A game has been asked for here and has not come in yet.
    private(set) var isStarting = false
    /// `match` was started from this device, not by someone else on the call.
    private(set) var startedHere = false

    @ObservationIgnored private let call: any FaceTimeCall
    @ObservationIgnored private let name: () -> String?
    @ObservationIgnored private let photo: () -> Data?
    @ObservationIgnored private let defaults: UserDefaults
    /// The latest game's link, to catch it up when the app comes back to the front.
    @ObservationIgnored private weak var link: (any NearbyLink)?
    /// The side played in the last game on a call, so that the next one gives the other.
    @ObservationIgnored private var lastSide: Side?

    /// - Parameters:
    ///   - name: the name this player goes by, if any, for the other player to see.
    ///   - photo: this player's photo as it is sent (`NearbyPhoto`), if any.
    init(
        call: any FaceTimeCall, name: @escaping () -> String?, photo: @escaping () -> Data? = { nil },
        defaults: UserDefaults = .standard
    ) {
        self.call = call
        self.name = name
        self.photo = photo
        self.defaults = defaults
        call.onEligibility = { [weak self] in self?.isOnCall = $0 }
        call.onGame = { [weak self] in self?.arrived($0) }
        call.listen()
    }

    /// Over FaceTime, under the name and picture a game nearby shows.
    static func faceTime(account: Account) -> SharePlayLobby {
        SharePlayLobby(
            call: GroupActivityCall(),
            name: { [weak account] in account.flatMap(NearbyLobby.name(of:)) },
            photo: { [weak account] in account?.nearbyPhoto })
    }

    /// Nothing to wait for: no game is being started, and none is waiting that can still be played.
    var isIdle: Bool { !isStarting && (match == nil || match?.trouble == .ended) }

    /// Starts a game for everyone on the call; it comes in here as it does on theirs.
    func start() {
        guard !isStarting else { return }
        cancel()
        isStarting = true
        Task {
            if await !call.startGame() { isStarting = false }
        }
    }

    /// Stops waiting: leaves the call's game, if there is one. The call goes on.
    func cancel() {
        isStarting = false
        match?.leave()
        match = nil
    }

    /// The game, once paired, for the board to play. It is the board's to leave from now on.
    func take() -> NearbyMatch? {
        guard let match, match.isPaired else { return nil }
        self.match = nil
        lastSide = match.side
        return match
    }

    /// Anything said while the app was away is said again.
    func appBecameActive() {
        link?.onLink?()
    }

    private func arrived(_ link: any NearbyLink) {
        match?.leave()
        startedHere = isStarting
        isStarting = false
        self.link = link
        let next = NearbyMatch(
            token: NearbyMatch.newToken(preferring: lastSide?.opponent), name: name(), photo: photo(),
            variant: VariantPicker.chosen(in: defaults), link: link, isSharePlay: true)
        next.start()
        match = next
    }
}
