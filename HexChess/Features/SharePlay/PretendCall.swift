import Foundation

/// A FaceTime call that is not one, for UI tests: the simulator has no FaceTime. On it, Ada is
/// always ready to play: she joins a game a moment after it starts, takes the side this device
/// leaves her, and never moves.
@MainActor
final class PretendCall: FaceTimeCall {
    var onEligibility: ((Bool) -> Void)?
    var onGame: ((any NearbyLink) -> Void)?

    private let isOnCall: Bool
    private let friendStarts: Bool
    /// Kept here: a link holds its air only weakly.
    private var air: NearbyAir?
    private var friend: NearbyMatch?

    /// - Parameters:
    ///   - isOnCall: whether the main menu is to offer SharePlay.
    ///   - friendStarts: Ada has started a game already, as when the app is opened by FaceTime's
    ///     Join.
    init(isOnCall: Bool, friendStarts: Bool) {
        self.isOnCall = isOnCall || friendStarts
        self.friendStarts = friendStarts
    }

    func listen() {
        onEligibility?(isOnCall)
        if friendStarts {
            Task { await startGame() }
        }
    }

    @discardableResult
    func startGame() async -> Bool {
        guard isOnCall else { return false }
        friend?.leave()
        let air = NearbyAir()
        let friend = NearbyMatch(
            name: "Ada", photo: AppEnvironment.madeUpAvatar(initial: "A", hue: 0.6), variant: .glinski,
            link: air.link(), isSharePlay: true)
        self.air = air
        self.friend = friend
        onGame?(air.link())
        // Long enough for a test to see the page that waits for her.
        Task {
            try? await Task.sleep(for: .seconds(2))
            friend.start()
        }
        return true
    }
}

extension SharePlayLobby {
    /// On the made-up call, as the launch arguments say (`AppEnvironment.LaunchArgument`).
    static func pretend() -> SharePlayLobby {
        SharePlayLobby(
            call: PretendCall(
                isOnCall: AppEnvironment.contains(.faceTimeCall),
                friendStarts: AppEnvironment.contains(.faceTimeJoin)),
            name: { nil })
    }
}
