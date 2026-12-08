import Combine
import Foundation
import GroupActivities
import HexChessFormats

/// One game's way over a FaceTime call: the SharePlay session and its messenger, which
/// `NearbyMatch` talks over as it does over Bluetooth. Everyone who has joined hears everyone else,
/// and the call says who has gone from it.
@MainActor
final class SharePlayLink: NearbyLink {
    var onReceive: ((Data) -> Void)?
    var onLink: (() -> Void)?
    var onGone: ((String) -> Void)?
    var onTrouble: ((NearbyTrouble?) -> Void)?

    private let session: GroupSession<HexChessActivity>
    private let messenger: GroupSessionMessenger
    private var listening: [Task<Void, Never>] = []
    /// Who has joined the game, as last heard.
    private var present: Set<Participant> = []
    /// Each one's token (`NearbyMatch`), learned from what they say, to name them when they go.
    private var tokens: [Participant: String] = [:]
    private var isStopped = false

    init(session: GroupSession<HexChessActivity>) {
        self.session = session
        messenger = GroupSessionMessenger(session: session, deliveryMode: .reliable)
    }

    /// Joins the call's game.
    func start() {
        guard listening.isEmpty, !isStopped else { return }
        // Asked for before joining, so that nothing said on arrival is missed.
        let messages = messenger.messages(of: Data.self)
        listening = [
            Task { [weak self] in
                for await (data, context) in messages {
                    self?.received(data, from: context.source)
                }
            },
            Task { [weak self, session] in
                for await participants in session.$activeParticipants.values {
                    self?.seat(participants)
                }
            },
            Task { [weak self, session] in
                for await state in session.$state.values {
                    guard case .invalidated(let reason) = state else { continue }
                    sharePlayLog.info("The call's game ended: \(reason.localizedDescription)")
                    self?.onTrouble?(.ended)
                    return
                }
            },
        ]
        session.join()
    }

    /// What is said before anyone else has joined goes nowhere; `onLink` has it said again as they
    /// arrive.
    func send(_ data: Data) {
        guard !isStopped else { return }
        let messenger = messenger
        Task {
            do {
                try await messenger.send(data)
            } catch {
                sharePlayLog.debug("A message didn't go: \(error.localizedDescription)")
            }
        }
    }

    /// Leaves the game. The call goes on.
    func stop() {
        guard !isStopped else { return }
        isStopped = true
        for task in listening { task.cancel() }
        listening = []
        session.leave()
    }

    private func received(_ data: Data, from source: Participant) {
        guard !isStopped else { return }
        if let sender = NearbyMessage(data)?.sender { tokens[source] = sender }
        onReceive?(data)
    }

    private func seat(_ participants: Set<Participant>) {
        guard !isStopped else { return }
        let arrived = participants.subtracting(present).subtracting([session.localParticipant])
        let gone = present.subtracting(participants)
        present = participants
        for participant in gone {
            if let token = tokens.removeValue(forKey: participant) { onGone?(token) }
        }
        if !arrived.isEmpty { onLink?() }
    }
}
