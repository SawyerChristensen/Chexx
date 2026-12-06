import AVFoundation

/// The game's short sounds, played from this package's own files, so the app and the iMessage app
/// play the same ones and neither reaches for `Bundle.main`.
///
/// A move and a check each have two voices, played in turn, because the check sound comes right
/// after the move's and a single voice would cut one of them off.
///
/// The players live on this actor, off the main thread. Making, preparing and starting an
/// `AVAudioPlayer` goes through the audio session, which can stall the thread it runs on; on the
/// main thread Xcode reports each one as an *AVAudioSession Hang Risk*. `play` only queues the
/// sound, so it returns at once, and the sounds play in the order they were asked for.
public actor SoundEffects {
    public enum Sound: String, CaseIterable, Sendable {
        case move = "piece_move"
        case lightMove = "piece_move_light"
        case check
        case win = "game_win"
        case loss = "game_loss"

        var url: URL? {
            let type = self == .win || self == .loss ? "mp3" : "caf"
            return Bundle.module.url(forResource: rawValue, withExtension: type)
                ?? Bundle.module.url(forResource: rawValue, withExtension: type, subdirectory: "Sounds")
        }
    }

    private static let voices = 2
    private static let volume: Float = 0.1
    private var preloaded: [Sound: [AVAudioPlayer]] = [:]
    private var nextVoice: [Sound: Int] = [:]
    /// Keeps a sound that is not preloaded, the end-of-game ones, alive while it plays.
    private var oneShot: AVAudioPlayer?
    /// The sounds `play` was asked for, in order. One task loads the players and then plays these
    /// as they come; it ends when this object goes.
    private let requests: AsyncStream<Sound>.Continuation

    public init() {
        let (stream, requests) = AsyncStream.makeStream(of: Sound.self)
        self.requests = requests
        Task { [weak self] in
            await self?.preload()
            for await sound in stream {
                await self?.start(sound)
            }
        }
    }

    deinit {
        requests.finish()
    }

    /// Plays `sound` soon after, on this actor. Returns at once.
    public nonisolated func play(_ sound: Sound) {
        requests.yield(sound)
    }

    private func preload() {
        #if os(iOS)
        // Mixed with the player's own music or podcast, as the menu's music is (`MenuMusic`). With
        // the default category, and the menu's music off, the first move or press of a menu button
        // would stop theirs.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        #endif
        for sound in [Sound.move, .check] {
            guard let url = sound.url else { continue }
            for _ in 0..<Self.voices {
                guard let player = try? AVAudioPlayer(contentsOf: url) else { break }
                player.volume = Self.volume
                player.prepareToPlay()
                preloaded[sound, default: []].append(player)
            }
        }
    }

    private func start(_ sound: Sound) {
        if let players = preloaded[sound], !players.isEmpty {
            let voice = nextVoice[sound, default: 0]
            nextVoice[sound] = voice + 1
            let player = players[voice % players.count]
            player.currentTime = 0
            player.play()
            return
        }
        guard let url = sound.url, let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.volume = Self.volume
        player.play()
        oneShot = player
    }
}
