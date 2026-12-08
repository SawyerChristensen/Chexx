import GroupActivities
import OSLog

nonisolated let sharePlayLog = Logger(subsystem: "SawyerChristensen.Chexx", category: "SharePlay")

/// A game on a FaceTime call, which FaceTime asks everyone else on the call to join. It carries
/// nothing: the devices agree who plays which side over the call, as they do over Bluetooth
/// (`NearbyMatch`).
nonisolated struct HexChessActivity: GroupActivity {
    static let activityIdentifier = "SawyerChristensen.Chexx.game"

    var metadata: GroupActivityMetadata {
        var metadata = GroupActivityMetadata()
        metadata.type = .playTogether
        // The brand stays English, as it does everywhere in the app.
        metadata.title = "Hex Chess"
        return metadata
    }
}

/// The FaceTime call, as `SharePlayLobby` sees it: the real one (`GroupActivityCall`), or under UI
/// test, where there is no FaceTime, a made-up one (`PretendCall`).
@MainActor
protocol FaceTimeCall: AnyObject {
    /// Whether there is a call a game can be started on: told at once, and as it changes.
    var onEligibility: ((Bool) -> Void)? { get set }
    /// Each game that comes in on the call, started here or by someone else on it.
    var onGame: ((any NearbyLink) -> Void)? { get set }

    /// Starts telling the two above. Once, as the app opens, so that a launch from FaceTime's Join
    /// finds it listening.
    func listen()
    /// Starts a game for everyone on the call. False if the system would not.
    func startGame() async -> Bool
}

/// FaceTime through GroupActivities.
@MainActor
final class GroupActivityCall: FaceTimeCall {
    var onEligibility: ((Bool) -> Void)?
    var onGame: ((any NearbyLink) -> Void)?

    private let observer = GroupStateObserver()
    private var listening: [Task<Void, Never>] = []

    func listen() {
        guard listening.isEmpty else { return }
        onEligibility?(observer.isEligibleForGroupSession)
        listening = [
            Task { [weak self, observer] in
                for await isEligible in observer.$isEligibleForGroupSession.values {
                    self?.onEligibility?(isEligible)
                }
            },
            Task { [weak self] in
                for await session in HexChessActivity.sessions() {
                    sharePlayLog.info("A game came in on the call.")
                    self?.onGame?(SharePlayLink(session: session))
                }
            },
        ]
    }

    func startGame() async -> Bool {
        do {
            return try await HexChessActivity().activate()
        } catch {
            sharePlayLog.error("Couldn't start SharePlay: \(error.localizedDescription)")
            return false
        }
    }
}
