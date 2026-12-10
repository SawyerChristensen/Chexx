import Foundation

// The account requests and answers as the server writes them (`docs/CLOUDFLARE_PLAN.md` §4.1;
// `Backend/cloudflare/src/accounts/routes.ts`). `Tests/Support/Wire` holds an example of each,
// which both the app's tests and the server's read.

/// `POST /v1/session`.
struct SessionRequest: Encodable {
    let proof: WireProof
    let device: Device
    let legacy: Legacy?

    struct Device: Encodable {
        /// 43 characters, base64url.
        let secret: String
    }

    struct Legacy: Encodable {
        let firebaseIdToken: String
    }
}

/// `POST /v1/me/identities`.
struct LinkRequest: Encodable {
    let proof: WireProof
}

/// A proof as the server reads it: `{kind: "gamecenter", publicKeyURL, …}`.
struct WireProof: Encodable {
    let proof: SignInProof

    init(_ proof: SignInProof) { self.proof = proof }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        switch proof {
        case .device:
            try container.encode("device", forKey: Key("kind"))
        case .gameCenter(let gameCenter):
            try container.encode("gamecenter", forKey: Key("kind"))
            try container.encode(gameCenter.publicKeyURL, forKey: Key("publicKeyURL"))
            try container.encode(gameCenter.signature, forKey: Key("signature"))
            try container.encode(gameCenter.salt, forKey: Key("salt"))
            try container.encode(gameCenter.timestamp, forKey: Key("timestamp"))
            try container.encode(gameCenter.teamPlayerID, forKey: Key("teamPlayerID"))
            try container.encode(gameCenter.bundleID, forKey: Key("bundleID"))
            try container.encode(gameCenter.displayName, forKey: Key("displayName"))
        case .apple(let identityToken, let nonce):
            try container.encode("apple", forKey: Key("kind"))
            try container.encode(identityToken, forKey: Key("identityToken"))
            try container.encode(nonce, forKey: Key("nonce"))
        case .google(let idToken):
            try container.encode("google", forKey: Key("kind"))
            try container.encode(idToken, forKey: Key("idToken"))
        case .dev(let name):
            try container.encode("dev", forKey: Key("kind"))
            try container.encode(name, forKey: Key("name"))
        }
    }
}

/// `POST /v1/session`'s answer.
struct SignInAnswer: Decodable {
    let token: String
    /// Milliseconds since 1970.
    let expires: Double
    let player: ServerPlayer
    let happened: SignInHappening
    let legacy: LegacyClaim?

    var expiry: Date { Date(timeIntervalSince1970: expires / 1000) }
}

/// `POST /v1/me/identities`'s answer: a token only when the account signed in is another now.
struct LinkAnswer: Decodable {
    let player: ServerPlayer
    let happened: SignInHappening
    let token: String?
    let expires: Double?

    var expiry: Date? { expires.map { Date(timeIntervalSince1970: $0 / 1000) } }
}

/// `{version}`, for a photo put up.
struct AvatarAnswer: Decodable {
    let version: String
}

/// `POST /v1/me/achievements`'s answer: everything the server keeps now.
struct AchievementsAnswer: Decodable {
    let achievements: [String: Bool]
    let progress: AchievementProgress
}

/// `PATCH /v1/me`.
struct ProfileChange: Encodable {
    let name: String?
    let country: String?
}

/// `PUT /v1/me/devices/<token>`.
struct DeviceRequest: Encodable {
    let kind: String
    /// A build run from Xcode, whose token only APNs' sandbox knows.
    let sandbox: Bool
    let turns: Bool

    /// A build run from Xcode gets its tokens, the device's and its Live Activities', from APNs'
    /// sandbox.
    static var isSandbox: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}

extension ServerPlayer: Decodable {
    private enum Key: String, CodingKey {
        case id, name, country, elo, guest, avatar, photoURL, achievements, progress, identities, created
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        let guest = try container.decodeIfPresent(Bool.self, forKey: .guest) ?? false
        let created = try container.decodeIfPresent(Double.self, forKey: .created)
        self.init(
            id: try container.decode(String.self, forKey: .id),
            name: try container.decodeIfPresent(String.self, forKey: .name) ?? "",
            country: try container.decodeIfPresent(String.self, forKey: .country) ?? "",
            elo: guest ? nil : try container.decodeIfPresent(Int.self, forKey: .elo),
            providers: Set(try container.decodeIfPresent([String].self, forKey: .identities)?
                .compactMap(AccountProvider.init(rawValue:)) ?? []),
            avatar: try container.decodeIfPresent(String.self, forKey: .avatar),
            photoURL: try container.decodeIfPresent(String.self, forKey: .photoURL).flatMap(URL.init(string:)),
            achievements: try container.decodeIfPresent([String: Bool].self, forKey: .achievements) ?? [:],
            progress: try container.decodeIfPresent(AchievementProgress.self, forKey: .progress) ?? AchievementProgress(),
            created: created.map { Date(timeIntervalSince1970: $0 / 1000) })
    }
}
