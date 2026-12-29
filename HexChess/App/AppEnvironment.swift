import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats
import HexChessUI
import SwiftUI

/// How this process was launched, and what that changes.
///
/// XCUITest drives the real app, and in normal operation launching it signs in to the Hex Chess
/// server, authenticates Game Center, registers for push, and reads and writes saved games in the
/// Documents directory. None of that belongs in a test: it needs a network, the results are
/// not repeatable, and it would leave real saves and a real anonymous account behind.
///
/// `-uiTesting` turns all of it off, and so does hosting the unit tests. `AppComposition` reads
/// `isOffline` once and builds in-memory stand-ins; nothing else needs to ask.
enum AppEnvironment {

    enum LaunchArgument: String, CaseIterable {
        /// Offline mode: no server, no Firebase, no Game Center, no push, saves kept away from real
        /// ones.
        case uiTesting = "-uiTesting"
        /// Remove anything a previous test run saved before this launch reads it.
        case resetSavedGames = "-uiTestingResetSavedGames"
        /// Start the main menu with a resumable single-player game already on disk.
        case seedSinglePlayerGame = "-uiTestingSeedSinglePlayerGame"
        /// Fill the profile's Game History with a game of every kind.
        case seedGameHistory = "-uiTestingSeedGameHistory"
        /// Fill the in-memory server's leaderboard with made-up players, this device's among them.
        case seedLeaderboard = "-uiTestingSeedLeaderboard"
        /// Someone joins every online game this device makes, a moment later: Ada, who never
        /// moves and accepts any draw offered her (`InMemoryServer.standIn`).
        case onlineOpponent = "-uiTestingOnlineOpponent"
        /// On a made-up FaceTime call (`PretendCall`): the main menu offers SharePlay, and Ada
        /// joins any game started.
        case faceTimeCall = "-uiTestingFaceTimeCall"
        /// On that call, with a game Ada has started already, as when FaceTime's Join opens the app.
        case faceTimeJoin = "-uiTestingFaceTimeJoin"
        /// Start signed in as a player who has moved to Game Center, with a few achievements.
        case seedGameCenterProfile = "-uiTestingSeedGameCenterProfile"
        /// Start signed in as a 1.x player who has not: Google, and a name of their own choosing.
        case seedLegacyProfile = "-uiTestingSeedLegacyProfile"
        /// Debug builds only: play on the server at this address, `-serverURL
        /// http://127.0.0.1:8787/v1` for `npm run dev` in `Backend/cloudflare`. Under `-uiTesting`
        /// only an address on this Mac is taken.
        case serverURL = "-serverURL"
        /// Debug builds only, with `-serverURL`: sign in as this made-up player in place of Game
        /// Center, which the local server allows (`-devPlayer alice`).
        case devPlayer = "-devPlayer"
        /// Opens with this link, as if it had been tapped: an invite (`GameLink`), `-invite
        /// https://owlorchard.com/hexchess/join/ABCDEF`, or a finished game's (`SharedGame`),
        /// `-invite https://owlorchard.com/hexchess/game?g=glinski&m=…`. The simulator cannot be
        /// handed one until the site's association file is live.
        case invite = "-invite"
        /// Under UI test, play the launch animation (`LaunchCurtain`), which UI tests otherwise
        /// skip, since it takes the first touches.
        case launchAnimation = "-launchAnimation"
    }

    /// Whether this process was launched by the UI tests.
    static let isUITesting = contains(.uiTesting)

    /// No server, no Firebase, no Game Center, no push: under UI test, and while the app hosts the
    /// unit tests, so that no test reaches the real server or Firebase. `AppComposition` builds
    /// in-memory stand-ins instead, and never configures Firebase; only `-serverURL` points a Debug
    /// build at a server on this Mac.
    static let isOffline = isUITesting || isHostingUnitTests

    /// XCTest sets this in the app it injects the unit tests into.
    private static let isHostingUnitTests =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    static func contains(_ argument: LaunchArgument) -> Bool {
        ProcessInfo.processInfo.arguments.contains(argument.rawValue)
    }

    /// The word after `argument`, if it was given one.
    static func value(of argument: LaunchArgument) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument.rawValue), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// The real server, the App Store's.
    static let productionServerURL = URL(string: "https://hexchess.owlorchard.com/v1")!

    /// The Hex Chess server: the build setting `HEXCHESS_SERVER_URL`, through `Info.plist`.
    /// Staging for builds run from Xcode and for TestFlight; on launch day (phase C6) the Release
    /// configuration's turns to production, for the App Store (`docs/CLOUDFLARE_PLAN.md` §9.2).
    static let serverURL: URL = {
        let address = Bundle.main.object(forInfoDictionaryKey: "HexChessServerURL") as? String ?? ""
        return URL(string: address) ?? productionServerURL
    }()

    /// A server on this Mac, for a Debug build launched with `-serverURL`: then the app plays on
    /// it, under `-uiTesting` too, and Firebase is never configured. Nil otherwise.
    static let localServerURL: URL? = {
        #if DEBUG
        guard let address = value(of: .serverURL), let url = URL(string: address),
              let host = url.host(), ["http", "https"].contains(url.scheme) else { return nil }
        // Under test nothing reaches a network, but the Mac itself.
        guard !isOffline || ["127.0.0.1", "localhost", "::1"].contains(host) else { return nil }
        return url
        #else
        return nil
        #endif
    }()

    /// The made-up player a Debug build signs in as on a local server, in place of Game Center.
    static let devPlayer: String? = localServerURL == nil ? nil : value(of: .devPlayer)

    /// Where saved games are kept: Documents, or under UI test a folder of its own there, so a test
    /// run can never read or overwrite a real player's saves.
    static var documentsDirectory: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        guard isUITesting else { return documents }
        let isolated = documents.appendingPathComponent("UITesting", isDirectory: true)
        try? FileManager.default.createDirectory(at: isolated, withIntermediateDirectories: true)
        return isolated
    }

    /// Where every game played is kept: with the iMessage app's, or under UI test with that run's
    /// saved games.
    static var history: GameHistory {
        guard isUITesting else { return GameHistory(appGroup: SharedSetting.appGroup) }
        return GameHistory(directory: documentsDirectory.appendingPathComponent("Games", isDirectory: true))
    }

    /// Applies whatever launch state the tests asked for. Called once, at launch.
    ///
    /// Reset runs before seeding, since reset empties the directory the seed writes into.
    static func prepareForUITestingIfNeeded() {
        guard isUITesting else { return }
        if contains(.resetSavedGames) { resetSavedState() }
        if contains(.seedSinglePlayerGame) { seedResumableSinglePlayerGame() }
        if contains(.seedGameHistory) { seedGameHistory() }
    }

    private static func resetSavedState() {
        let directory = documentsDirectory
        let contents = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for url in contents ?? [] {
            try? FileManager.default.removeItem(at: url)
        }
        // Every key the app owns, and only those, so nothing else on the simulator is touched.
        for key in SettingsKey.allCases {
            UserDefaults.standard.removeObject(for: key)
        }
        // The settings shared with the iMessage app, and where 1.x kept them.
        for setting in SharedSetting.allCases {
            UserDefaults.appGroup.removeObject(forKey: setting.name)
            UserDefaults.standard.removeObject(forKey: setting.name)
        }
        for achievement in AchievementID.allCases {
            UserDefaults.standard.removeObject(forKey: achievement.rawValue)
        }
    }

    /// The account offline: a guest, or the signed-in player a test asked for.
    static func offlineAccountBackend() -> OfflineAccountBackend {
        let isGameCenter = contains(.seedGameCenterProfile)
        guard isGameCenter || contains(.seedLegacyProfile) else { return OfflineAccountBackend() }
        let name = isGameCenter ? "Robin" : "Robin the Rook"
        // On the device too, as a launch after signing in finds it, so the profile shows at once.
        UserDefaults.standard.set(true, for: .isLoggedIn)
        UserDefaults.standard.set(name, for: .displayName)
        UserDefaults.standard.set("CA", for: .country)
        UserDefaults.standard.set(1243, for: .eloScore)
        return OfflineAccountBackend(player: ServerPlayer(
            id: "profile", name: name, country: "CA", elo: 1243,
            providers: isGameCenter ? [.gameCenter] : [.google],
            achievements: ["hexceptional_win": true, "hex_machina": true, "hexcalibur": true, "hexathon": true]))
    }

    /// A game against the CPU at the opening position, so a test can resume one without playing
    /// first. Written before the menu looks for it.
    private static func seedResumableSinglePlayerGame() {
        let variant = Variant.glinski
        SavedGames(directory: documentsDirectory).save(
            SavedGame(variant: variant.id, rulesRevision: variant.rulesRevision, moves: [],
                      opponent: .cpu(side: .black, level: CPULevel.medium.id), savedAt: Date()),
            to: .singlePlayer)
    }

    /// A game of every kind, each played before the last: White's mate in nine, whole or broken
    /// off.
    private static func seedGameHistory() {
        let link = "https://owlorchard.com/hexchess/game?g=glinski&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw"
        guard let url = URL(string: link), let mate = try? SharedGame(url: url).game(),
              let half = try? Game(mate.variant, trusting: Array(mate.moves.prefix(8))) else { return }
        let resigned = half.ended(.resignation(winner: .black))?.game ?? half
        let drawn = half.ended(.agreement)?.game ?? half
        let games: [(Game, GameRecord.Opponent, Side?)] = [
            (mate, .cpu(level: CPULevel.hard.id), .white),
            (mate, .online(SharedGame.Player(name: "Ada 🇬🇧", id: "ada"), code: "ABCDEF", isRandomMatch: false), .black),
            (resigned, .online(SharedGame.Player(name: "Tomás Ribeiro 🇵🇹"), code: "GHJKLM", isRandomMatch: true), .black),
            (half, .passAndPlay, nil),
            (drawn, .nearby(SharedGame.Player(name: "Yuki 🇯🇵"), isSharePlay: false), .white),
            (mate, .messages, .black),
            (half, .cpu(level: CPULevel.extraHard.id), .black),
            (mate, .passAndPlay, nil),
            (resigned, .nearby(SharedGame.Player(name: "Amélie 🇫🇷"), isSharePlay: true), .white),
        ]
        for (index, (game, opponent, side)) in games.enumerated() {
            history.keep(game, as: nil, against: opponent, side: side, at: .now.addingTimeInterval(-50_000 * Double(index)))
        }
    }

    /// Sixty made-up players, and this device's guest in 45th place: enough to scroll, with the
    /// player's own row out of sight below the first screenful on any device. Two in three have a
    /// Game Center photo; the rest have not moved to Game Center, and show their initial.
    static func seedLeaderboard(into server: InMemoryServer, you playerID: String?) {
        let names = [
            "Magda", "hexmaster", "Tomás Ribeiro", "Yuki", "Anneke de Vries", "bishop_of_bree",
            "Leilani", "Oskar", "Priya Raman", "Matteo", "Chen Wei", "Ingrid", "Kwame",
            "Sofía Castillo", "Rafael", "Hannah", "Juhani", "Amélie", "Dmytro", "Seo-yeon", "Liam",
            "Zeynep", "Mateus", "Olivia", "Noah", "Fatima", "Erik", "Isabela", "Viktor", "Grace",
        ]
        let countries = [
            "PL", "US", "PT", "JP", "NL", "GB", "US", "SE", "IN", "IT", "CN", "NO", "GH", "MX", "BR",
            "DE", "FI", "FR", "UA", "KR", "IE", "TR", "", "AU", "CA", "MA", "DK", "AR", "CZ", "NZ",
        ]
        for rank in 0..<60 {
            let name = names[rank % names.count] + (rank < names.count ? "" : " \(rank / names.count + 1)")
            server.putPlayer(
                "seed\(rank)", name: name, country: countries[(rank * 7) % countries.count], elo: 1980 - rank * 17,
                photo: rank % 3 == 2 ? nil : madeUpAvatar(initial: name.prefix(1), hue: Double(rank * 37 % 100) / 100))
        }
        if let playerID {
            server.putPlayer(playerID, name: "Robin", country: "CA", elo: 1980 - 44 * 17 + 1)
        }
    }

    /// A stand-in for a Game Center photo: an initial on a colour, a JPEG as `Account.setAvatar`
    /// puts it up.
    static func madeUpAvatar(initial: Substring, hue: Double) -> Data? {
        let renderer = ImageRenderer(content: Text(initial)
            .font(.system(size: 64, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 128, height: 128)
            .background(Color(hue: hue, saturation: 0.5, brightness: 0.75)))
        return renderer.cgImage?.squareJPEG(side: 128, quality: 0.75)
    }
}
