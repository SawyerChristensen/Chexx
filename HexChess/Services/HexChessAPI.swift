import Foundation

/// The one way the app reaches the Hex Chess server (`Backend/cloudflare`; the requests are in
/// `docs/CLOUDFLARE_PLAN.md` §4): JSON over HTTPS, and a socket for each open game and for Random
/// Match. `WorkerAccountBackend` and `WorkerServer` talk through it.
///
/// It holds the session token. A request made before there is one, or after it has run out, signs
/// in again with the device's secret first, with nothing on screen (§3.2): every account on a
/// device holds that device's secret.
///
/// Built once, by `AppComposition`, and only when the app is to reach a server: never under test,
/// unless a Debug build is pointed at a server on the Mac with `-serverURL`. Everything here runs
/// on the main actor, and `URLSession`'s `async` methods hand back there, so no SDK calls back on
/// another thread.
@MainActor
final class HexChessAPI {
    /// Such as `https://hexchess.owlorchard.com/v1`.
    let base: URL
    private let urlSession: URLSession
    private let secret: DeviceSecret
    /// `X-HexChess-Client`: the platform, the version and the build, so that the server can tell an
    /// app it no longer serves to update.
    private let client: String
    private var session: Session?
    /// The device sign-in under way, which every request that needs one waits for.
    private var signingIn: Task<Session, Error>?
    /// Counts sign-ins as they start, so that one which started earlier and finished later does not
    /// put back the account an explicit sign-in moved away from.
    private var signIns = 0

    private struct Session {
        let token: String
        let expires: Date
        let player: String
    }

    init(base: URL, urlSession: URLSession = HexChessAPI.urlSession, secret: DeviceSecret = .keychain,
         client: String = HexChessAPI.client) {
        self.base = base
        self.urlSession = urlSession
        self.secret = secret
        self.client = client
    }

    /// Who the server knows this device as, once it has said.
    var playerID: String? { session?.player }

    // MARK: - Signing in

    /// `POST /v1/session`: signs this device in with `proof`, and with the 1.x Firebase sign-in when
    /// there still is one (`docs/CLOUDFLARE_PLAN.md` §6.2).
    func signIn(_ proof: SignInProof, legacy firebaseIdToken: String? = nil) async throws -> SignInAnswer {
        signIns += 1
        let number = signIns
        let body = SessionRequest(
            proof: WireProof(proof), device: .init(secret: try secret.current()),
            legacy: firebaseIdToken.map { .init(firebaseIdToken: $0) })
        let answer: SignInAnswer = try await decode(perform("POST", "session", json: body, signedIn: false))
        if number == signIns {
            session = Session(token: answer.token, expires: answer.expiry, player: answer.player.id)
        }
        return answer
    }

    /// `POST /v1/me/identities`: adds a way in to the account signed in. When it folds this account
    /// into another, the answer carries a token for that one, which is used from then on.
    func link(_ proof: SignInProof) async throws -> LinkAnswer {
        let answer: LinkAnswer = try await decode(perform("POST", "me/identities", json: LinkRequest(proof: WireProof(proof))))
        if let token = answer.token, let expiry = answer.expiry {
            signIns += 1
            session = Session(token: token, expires: expiry, player: answer.player.id)
        }
        return answer
    }

    /// A new secret for this device, and no session: the device is a stranger to the account it
    /// was on, and signs in next as a new guest.
    func forgetDevice() throws {
        _ = try secret.renew()
        signIns += 1
        session = nil
        signingIn?.cancel()
        signingIn = nil
    }

    // MARK: - Requests

    func get<Answer: Decodable>(_ path: String) async throws -> Answer {
        try await decode(perform("GET", path, body: nil))
    }

    /// Nil for a 404.
    func find<Answer: Decodable>(_ path: String) async throws -> Answer? {
        do {
            return try await get(path) as Answer
        } catch ServerError.refused(status: 404, _) {
            return nil
        }
    }

    func send<Answer: Decodable>(_ method: String, _ path: String, json body: some Encodable) async throws -> Answer {
        try await decode(perform(method, path, json: body))
    }

    /// For a request whose answer says nothing worth reading.
    func send(_ method: String, _ path: String, json body: some Encodable) async throws {
        _ = try await perform(method, path, json: body)
    }

    func send(_ method: String, _ path: String, data: Data? = nil, contentType: String? = nil) async throws {
        _ = try await perform(method, path, body: data, contentType: contentType)
    }

    // MARK: - Sockets

    /// A socket to `path` (`games/<code>/socket`, `queue/socket`), opened and resumed, signed in as
    /// the device is.
    func socket(_ path: String) async throws -> URLSessionWebSocketTask {
        let session = try await validSession()
        guard var components = URLComponents(url: url(path), resolvingAgainstBaseURL: false) else {
            throw ServerError.unreachable
        }
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        guard let address = components.url else { throw ServerError.unreachable }
        var request = URLRequest(url: address)
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        request.setValue(client, forHTTPHeaderField: "X-HexChess-Client")
        let task = urlSession.webSocketTask(with: request)
        task.maximumMessageSize = 1 << 20
        task.resume()
        return task
    }

    /// A socket was turned away for want of a sign-in: the next one signs in afresh.
    func sessionRefused() {
        session = nil
    }

    // MARK: - Behind the requests

    private func perform(_ method: String, _ path: String, json body: some Encodable, signedIn: Bool = true) async throws -> Data {
        try await perform(method, path, body: Self.encoder.encode(body), contentType: "application/json", signedIn: signedIn)
    }

    /// Sends the request and hands back the answer's body. A 401 from a session that has run out
    /// signs in once more and tries again.
    private func perform(_ method: String, _ path: String, body: Data?, contentType: String? = nil,
                         signedIn: Bool = true) async throws -> Data {
        var triedAgain = false
        while true {
            var request = URLRequest(url: url(path))
            request.httpMethod = method
            request.setValue(client, forHTTPHeaderField: "X-HexChess-Client")
            if let body {
                request.httpBody = body
                request.setValue(contentType, forHTTPHeaderField: "Content-Type")
            }
            if signedIn {
                request.setValue("Bearer \(try await validSession().token)", forHTTPHeaderField: "Authorization")
            }
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await urlSession.data(for: request)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if (error as? URLError)?.code == .cancelled { throw CancellationError() }
                throw ServerError.unreachable
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) { return data }
            let refusal = (try? Self.decoder.decode(Refusal.self, from: data))?.error ?? ""
            if status == 401, signedIn, !triedAgain, refusal == "signIn" {
                session = nil
                triedAgain = true
                continue
            }
            throw ServerError(status: status, error: refusal)
        }
    }

    /// The session, signed in again with the device's secret if there is none or it has run out.
    private func validSession() async throws -> Session {
        if let session, session.expires.timeIntervalSinceNow > 60 { return session }
        if let signingIn { return try await signingIn.value }
        let task = Task { () throws -> Session in
            _ = try await signIn(.device)
            guard let session else { throw ServerError.refused(status: 401, error: "signIn") }
            return session
        }
        signingIn = task
        defer { if signingIn == task { signingIn = nil } }
        return try await task.value
    }

    /// `path` under the base, with its query, as in `leaderboard?limit=100`.
    private func url(_ path: String) -> URL {
        let parts = path.split(separator: "?", maxSplits: 1)
        let address = base.appending(path: String(parts.first ?? ""))
        guard parts.count == 2, var components = URLComponents(url: address, resolvingAgainstBaseURL: false) else {
            return address
        }
        components.percentEncodedQuery = String(parts[1])
        return components.url ?? address
    }

    /// Where a player's photo is: public, and never changed, since a new photo is a new version.
    func avatarURL(of playerID: String, version: String) -> URL {
        base.appending(path: "avatars").appending(path: playerID).appending(path: version)
    }

    private func decode<Answer: Decodable>(_ data: Data) throws -> Answer {
        do {
            return try Self.decoder.decode(Answer.self, from: data)
        } catch {
            print("The server's answer could not be read as \(Answer.self): \(error)")
            throw ServerError.unreachable
        }
    }

    // MARK: - Shared

    static let encoder = JSONEncoder()
    static let decoder = JSONDecoder()

    /// Short timeouts: a player waits on these, and every one of them is tried again later.
    static let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        configuration.httpAdditionalHeaders = ["Accept": "application/json"]
        return URLSession(configuration: configuration)
    }()

    /// Such as `iOS/2.0 (3)`.
    static let client: String = {
        #if os(macOS)
        let platform = "macOS"
        #else
        let platform = "iOS"
        #endif
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "2.0"
        let build = info["CFBundleVersion"] as? String ?? "0"
        return "\(platform)/\(version) (\(build))"
    }()
}

/// What the server said no with, or that it could not be reached.
enum ServerError: Error, Equatable {
    /// No network, the server down, or an answer that could not be read.
    case unreachable
    /// The server no longer serves this version of the app (HTTP 426).
    case updateRequired
    /// The server's own refusal: the HTTP status, and its `error`.
    case refused(status: Int, error: String)

    init(status: Int, error: String) {
        switch status {
        case 426: self = .updateRequired
        case 500...: self = .unreachable
        default: self = .refused(status: status, error: error)
        }
    }

    /// What the online pages say for it (`docs/CLOUDFLARE_PLAN.md` §4.3); nil for a refusal, which
    /// the page explains in its own words.
    var message: String? {
        switch self {
        case .unreachable: String(localized: "Online play isn't available right now. Try again later.")
        case .updateRequired: String(localized: "Update Hex Chess to play online.")
        case .refused: nil
        }
    }
}

/// The body of a refusal: `{error: "notFound"}`.
private struct Refusal: Decodable {
    let error: String
}
