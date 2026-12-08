import Foundation
import HexChessCore
import HexChessFormats
import Observation

/// A game with someone nearby, over Bluetooth, from looking for them to the last move: Join ›
/// Bluetooth on two devices, with no code, server or internet. Or with someone on a FaceTime call,
/// over SharePlay (`isSharePlay`, `SharePlayLobby`): the same game, the call in Bluetooth's place.
///
/// Everyone looking says hello to everyone in reach (`NearbyLink`), with a random token and the
/// device they have chosen. Each puts the tokens of those still looking in order, its own among
/// them, and chooses its neighbour: the first with the second, the third with the fourth, and so
/// on, so that a choice depends only on who is looking, never on the others' choices, which could
/// go round in a circle for ever. A device keeps its choice while that device chooses it back.
/// The two are paired once each knows the other has heard it choose: a hello carries its number
/// and the number of the partner's last hello heard, and a device pairs only when its partner has
/// heard a hello sent since it chose them. Without that, a hello heard late from someone who has
/// since chosen another would pair a device on its own. A paired device says so, and the others
/// leave it out. The lower token plays White, in the variant White last chose in the menu if
/// Black's device can play it, and Gliński's if not.
///
/// After that, every message about the game carries all its moves (`NearbyMessage`), so one heard
/// twice, or lost when a link drops and is made again, costs nothing: the next puts it right, and a
/// device that comes back catches up. `NearbyMode` waits on this for the other side's moves and
/// `NearbyReaction` hands it this device's, as for an online game. A player who gives the game up
/// says so in place of the moves, with them, from then on (`resign()`).
///
/// A paired device also sends its player's photo, if it has one, to its partner: there is no server
/// to fetch it from. It goes once on pairing, and again each time a link is made, in case it was
/// lost with the last one.
@MainActor
@Observable
final class NearbyMatch {
    /// Someone has been found, and the side, variant and name below are theirs to keep.
    private(set) var isPaired = false
    /// Why Bluetooth cannot look, if it cannot.
    private(set) var trouble: NearbyTrouble?
    /// The side played on this device.
    private(set) var side = Side.white
    private(set) var variant = Variant.glinski
    /// The name the other player goes by, if they have one.
    private(set) var opponentName: String?
    /// The other player's photo, a small JPEG, once it has arrived, if they have one.
    private(set) var opponentPhoto: Data?
    /// The other player has left the game.
    private(set) var opponentLeft = false
    /// The side that has given the game up, if either has.
    private(set) var resigned: Side?
    /// Everyone else in reach is already playing someone: on a group FaceTime call, whoever
    /// joins after the first two.
    private(set) var isFull = false
    /// Played over a FaceTime call rather than Bluetooth.
    let isSharePlay: Bool

    /// The game's moves, as far as this device knows them.
    @ObservationIgnored private(set) var moves: [Move] = []
    @ObservationIgnored let token: String
    @ObservationIgnored private let name: String?
    @ObservationIgnored private let photo: Data?
    @ObservationIgnored private let chosenVariant: Variant
    @ObservationIgnored private let link: any NearbyLink
    /// The last hello from each device in reach that is looking.
    @ObservationIgnored private var heard: [String: NearbyMessage] = [:]
    /// Devices that said goodbye: a hello of theirs heard late is not them back.
    @ObservationIgnored private var gone: Set<String> = []
    @ObservationIgnored private var partner: String?
    /// How many hellos this device has said.
    @ObservationIgnored private var said = 0
    /// The number of the hello that first chose `partner`, or that paired with them.
    @ObservationIgnored private var choseAt = 0
    /// The `seen` of the last hello said.
    @ObservationIgnored private var reported: Int?
    @ObservationIgnored private var hasLeft = false
    /// Told whenever there are more moves, or the game was given up.
    @ObservationIgnored private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]

    /// - Parameters:
    ///   - token: the token the link advertises, if it does (`BluetoothLink`).
    ///   - name: the name this player goes by, for the other player to see.
    ///   - photo: this player's photo as it is sent (`NearbyPhoto`), if they have one.
    ///   - variant: the one chosen in the menu, played if this device turns out to be White's.
    init(
        token: String = NearbyMatch.newToken(), name: String?, photo: Data? = nil, variant: Variant,
        link: any NearbyLink, isSharePlay: Bool = false
    ) {
        self.token = token
        self.name = name
        self.photo = photo
        chosenVariant = variant
        self.link = link
        self.isSharePlay = isSharePlay
    }

    /// Sixteen hex digits, so two devices never draw the same.
    ///
    /// - Parameter side: the side this device would sooner play, as after a game it played the
    ///   other. The lower token plays White, so the digits begin low or high to suit.
    static func newToken(preferring side: Side? = nil) -> String {
        let token = String(format: "%016llx", UInt64.random(in: 0...UInt64.max))
        guard let side else { return token }
        return (side == .white ? "0" : "f") + token.dropFirst()
    }

    /// Starts looking. The first time, this is what has the system ask about Bluetooth.
    func start() {
        link.onReceive = { [weak self] in self?.received($0) }
        link.onLink = { [weak self] in self?.linked() }
        link.onGone = { [weak self] in self?.lost($0) }
        link.onTrouble = { [weak self] in self?.troubled($0) }
        link.start()
        sayHello()
    }

    // MARK: - Playing

    /// The move after `moves`, once the other device has sent it. Nil if the match is left first.
    func move(after moves: [Move]) async -> Move? {
        for await _ in updates() {
            let known = self.moves
            guard known.count > moves.count, known.starts(with: moves) else { continue }
            return known[moves.count]
        }
        return nil
    }

    /// The game's moves, the last of them made here.
    func send(_ moves: [Move]) {
        self.moves = moves
        sendGame()
    }

    /// The player here gives the game up.
    func resign() {
        guard isPaired, !hasLeft, resigned == nil else { return }
        resigned = side
        sendGame()
        changed()
    }

    /// How the game ended, once either player has given it up. Not before `moves` are all of the
    /// game this device knows, so that the board has the last move first. Nil if the match is
    /// left first.
    func ending(after moves: [Move]) async -> Outcome? {
        for await _ in updates() {
            guard let resigned, self.moves.count <= moves.count else { continue }
            return .resignation(winner: resigned.opponent)
        }
        return nil
    }

    /// The game screen is closing, or Join stopped looking. Says goodbye, then lets go of
    /// Bluetooth once that has had a moment to go out.
    func leave() {
        guard !hasLeft else { return }
        hasLeft = true
        link.send(NearbyMessage(.bye, from: token, partner: isPaired ? partner : nil).data)
        for listener in listeners.values { listener.finish() }
        listeners = [:]
        let link = link
        Task {
            try? await Task.sleep(for: .seconds(1))
            link.stop()
        }
    }

    // MARK: - What the others say

    private func linked() {
        guard !hasLeft else { return }
        sayHello()
        if isPaired {
            sendGame()
            sendPhoto()
        }
    }

    /// The link has lost a device that said no goodbye. The partner is gone until it is heard from
    /// again; anyone else is forgotten.
    private func lost(_ sender: String) {
        guard !hasLeft else { return }
        heard[sender] = nil
        if isPaired {
            if sender == partner { opponentLeft = true }
        } else {
            choose()
        }
    }

    private func troubled(_ trouble: NearbyTrouble?) {
        self.trouble = trouble
        if trouble == .ended, isPaired { opponentLeft = true }
    }

    private func received(_ data: Data) {
        guard !hasLeft, let message = NearbyMessage(data), message.sender != token,
              !gone.contains(message.sender) else { return }
        // Back, after the link lost them.
        if isPaired, message.sender == partner { opponentLeft = false }
        switch message.kind {
        case .hello:
            // One heard twice, or after a newer one, over a second link.
            if let last = heard[message.sender], (message.number ?? 0) <= (last.number ?? 0) { return }
            heard[message.sender] = message
            if isPaired {
                guard message.sender == partner else { return }
                // The partner, not yet sure of this device, or back in reach: tell them again, and
                // catch them up.
                if (message.seen ?? 0) < choseAt { sayHello() }
                sendGame()
            } else {
                isFull = heard.values.count { $0.paired == true && $0.partner != token } >= 2
                choose()
            }
        case .moves, .resign:
            guard isPaired, message.sender == partner, message.partner == token,
                  let theirs = moves(in: message) else { return }
            let hasGivenUp = message.kind == .resign && resigned == nil
            if hasGivenUp { resigned = side.opponent }
            if theirs.count > moves.count, theirs.starts(with: moves) {
                moves = theirs
                changed()
            } else if hasGivenUp {
                changed()
            } else if moves.count > theirs.count, moves.starts(with: theirs) {
                // They missed one of ours.
                sendGame()
            }
        case .photo:
            // Perhaps before this device knows it is paired, so only the choice is asked for.
            guard message.sender == partner, message.partner == token,
                  let theirs = message.photo, NearbyPhoto.accepts(theirs), theirs != opponentPhoto else { return }
            opponentPhoto = theirs
        case .bye:
            heard[message.sender] = nil
            gone.insert(message.sender)
            if isPaired {
                // Perhaps before it knew it was paired.
                if message.sender == partner { opponentLeft = true }
            } else {
                choose()
            }
        }
    }

    /// Chooses whom to play, and says so if that changed, or if there is a newer hello of theirs to
    /// say was heard. Keeps the choice while they choose this device back; otherwise its neighbour
    /// among those looking, in the order of their tokens.
    private func choose() {
        let kept = partner.flatMap { heard[$0] }?.partner == token
        let choice = kept ? partner : neighbour
        if choice != partner {
            partner = choice
            opponentPhoto = nil
            sayHello()
            choseAt = said
        } else if seen != reported {
            sayHello()
        }
        // They chose this device, and have heard it choose them.
        if let choice, let theirs = heard[choice], theirs.partner == token, (theirs.seen ?? 0) >= choseAt {
            pair(with: theirs)
        }
    }

    /// The first of those looking goes with the second, the third with the fourth, and so on. Nil
    /// for the last of an odd number.
    private var neighbour: String? {
        let looking = (heard.values.filter { $0.paired != true }.map(\.sender) + [token]).sorted()
        guard let place = looking.firstIndex(of: token) else { return nil }
        let other = place.isMultiple(of: 2) ? place + 1 : place - 1
        return looking.indices.contains(other) ? looking[other] : nil
    }

    /// The number of the partner's last hello, if it chose this device.
    private var seen: Int? {
        partner.flatMap { heard[$0] }.flatMap { $0.partner == token ? $0.number : nil }
    }

    private func pair(with hello: NearbyMessage) {
        side = token < hello.sender ? .white : .black
        let mine = (chosen: chosenVariant.id.rawValue, playable: Self.playable)
        let theirs = (chosen: hello.variant ?? "", playable: hello.variants ?? [])
        let (white, black) = side == .white ? (mine, theirs) : (theirs, mine)
        variant = black.playable.contains(white.chosen)
            ? Variant.withID(Variant.ID(rawValue: white.chosen)) ?? .glinski : .glinski
        opponentName = hello.name
        isPaired = true
        // So that the partner, who may not be sure of this device yet, is.
        sayHello()
        choseAt = said
        sendPhoto()
    }

    // MARK: - Saying

    private func sayHello() {
        guard !hasLeft else { return }
        said += 1
        reported = seen
        link.send(NearbyMessage(
            .hello, from: token, number: said, partner: partner, seen: reported, paired: isPaired ? true : nil,
            name: name, variant: chosenVariant.id.rawValue, variants: Self.playable
        ).data)
    }

    /// Every move of the game so far, and that this player has given it up, if they have.
    private func sendGame() {
        guard isPaired, !hasLeft, let partner else { return }
        let texts = moves.map { MoveText.text(for: $0, in: variant) }
        let kind: NearbyMessage.Kind = resigned == side ? .resign : .moves
        link.send(NearbyMessage(kind, from: token, partner: partner, moves: texts).data)
    }

    private func changed() {
        for listener in listeners.values { listener.yield() }
    }

    private func sendPhoto() {
        guard isPaired, !hasLeft, let partner, let photo else { return }
        link.send(NearbyMessage(.photo, from: token, partner: partner, photo: photo).data)
    }

    /// Nil if any of them cannot be read.
    private func moves(in message: NearbyMessage) -> [Move]? {
        guard let texts = message.moves else { return nil }
        let moves = texts.compactMap { try? MoveText.move(from: $0, in: variant) }
        return moves.count == texts.count ? moves : nil
    }

    /// Now, for the game as it stands, then each time it changes: more moves, or given up. Only
    /// the newest matters.
    private func updates() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        guard !hasLeft else {
            continuation.finish()
            return stream
        }
        let id = UUID()
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.listeners[id] = nil }
        }
        continuation.yield()
        return stream
    }

    /// Only Gliński's while switching variants is off (`VariantPicker`), so that a partner on a
    /// build that can choose another does not bring it here.
    private static var playable: [String] {
        [Variant.glinski.id.rawValue]
        // Variant.all.map(\.id.rawValue)
    }
}

extension NearbyMatch: Hashable {
    nonisolated static func == (a: NearbyMatch, b: NearbyMatch) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
