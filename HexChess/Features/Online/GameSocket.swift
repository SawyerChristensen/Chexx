import Foundation

/// One open game's socket (`GET /v1/games/<code>/socket`), kept open until cancelled.
///
/// The server sends the game as it stands first, and then each change (`GameFrame`). A socket that
/// drops, as one does when the app goes to the background or the network changes, is opened again,
/// sooner at first and then less often; the game it sends first mends whatever was missed. Every
/// 25 seconds it asks the server for a pong, and one that does not come within 10 means the
/// connection is gone though nobody said so (`keepAlive`).
@MainActor
final class GameSocket: OnlineWatch {
    private let api: HexChessAPI
    private let code: String
    private let onChange: @MainActor (OnlineGame) -> Void
    private var game: OnlineGame?
    private var task: Task<Void, Never>?

    init(api: HexChessAPI, code: String, onChange: @escaping @MainActor (OnlineGame) -> Void) {
        self.api = api
        self.code = code
        self.onChange = onChange
        task = Task { [weak self] in await self?.run() }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    private func run() async {
        var pause: Duration = .seconds(1)
        while !Task.isCancelled {
            if await listen() { pause = .seconds(1) }
            if Task.isCancelled { return }
            // Gone, or never this player's: nothing more will come.
            if case .stop = lastEnding { return }
            try? await Task.sleep(for: pause)
            pause = min(pause * 2, .seconds(30))
        }
    }

    private enum Ending {
        case tryAgain, stop
    }

    private var lastEnding = Ending.tryAgain

    /// Listens until the socket closes. True if it got as far as hearing from the server.
    private func listen() async -> Bool {
        let socket: URLSessionWebSocketTask
        do {
            socket = try await api.socket("games/\(code)/socket")
        } catch {
            lastEnding = .tryAgain
            return false
        }
        let life = SocketLife()
        let keepingAlive = Self.keepAlive(socket, life)
        defer {
            keepingAlive.cancel()
            socket.cancel(with: .goingAway, reason: nil)
        }
        var heard = false
        do {
            try await withTaskCancellationHandler {
                while true {
                    let message = try await socket.receive()
                    life.heard()
                    heard = true
                    guard case .string(let text) = message,
                          let frame = try? HexChessAPI.decoder.decode(GameFrame.self, from: Data(text.utf8))
                    else { continue }
                    await received(frame)
                }
            } onCancel: {
                socket.cancel(with: .goingAway, reason: nil)
            }
        } catch {
            switch (socket.response as? HTTPURLResponse)?.statusCode {
            case 401:
                api.sessionRefused()
                lastEnding = .tryAgain
            case 403, 404:
                lastEnding = .stop
            default:
                lastEnding = .tryAgain
            }
        }
        return heard
    }

    private func received(_ frame: GameFrame) async {
        if case .game(let newer) = frame {
            show(newer)
        } else if let game, let newer = game.applying(frame) {
            show(newer)
        } else if case .move = frame, let fresh = try? await api.find("games/\(code)") as OnlineGame? {
            // A move this device cannot place: the game as it stands puts it right.
            show(fresh)
        }
    }

    private func show(_ newer: OnlineGame) {
        game = newer
        onChange(newer)
    }

    /// Pings the server every 25 seconds (`{"t":"ping"}`, which it answers with a pong without
    /// waking the game), and closes the socket if nothing at all comes back within 10: `receive()`
    /// then throws, and the socket is opened again.
    static func keepAlive(_ socket: URLSessionWebSocketTask, _ life: SocketLife) -> Task<Void, Never> {
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                if Task.isCancelled { return }
                let asked = ContinuousClock.now
                try? await socket.send(.string(#"{"t":"ping"}"#))
                try? await Task.sleep(for: .seconds(10))
                if Task.isCancelled { return }
                if life.lastHeard < asked {
                    socket.cancel(with: .goingAway, reason: nil)
                    return
                }
            }
        }
    }
}

/// When a socket last heard from the server, for `GameSocket.keepAlive`.
@MainActor
final class SocketLife {
    private(set) var lastHeard = ContinuousClock.now

    func heard() {
        lastHeard = .now
    }
}
