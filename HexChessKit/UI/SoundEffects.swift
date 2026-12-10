import AVFoundation

/// The game's short sounds, played from this package's own files, so the app and the iMessage app
/// play the same ones and neither reaches for `Bundle.main`.
///
/// Every sound's players are made once, when this is, and kept for as long as this is: make one
/// for the app (`AppComposition`) and one for the iMessage app's window, never one per game. An
/// `AVAudioPlayer` let go of just as it finishes playing is sent `finishedPlaying:` once it is
/// gone, and the app crashes. 1.x made a player for each sound and let the one before go: 11 of
/// its crash reports, 1.1 to 1.4.0, were that (December 2026).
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

        /// Players kept for it, played in turn.
        var voices: Int { self == .move || self == .check ? 2 : 1 }
    }

    private static let volume: Float = 0.1
    private var preloaded: [Sound: [AVAudioPlayer]] = [:]
    private var nextVoice: [Sound: Int] = [:]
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
        for sound in Sound.allCases {
            guard let url = sound.url else { continue }
            for _ in 0..<sound.voices {
                guard let player = try? AVAudioPlayer(contentsOf: url) else { break }
                player.volume = Self.volume
                player.prepareToPlay()
                preloaded[sound, default: []].append(player)
            }
        }
    }

    /// A sound whose players could not be made plays nothing. One made here would be let go of
    /// when the next took its place, perhaps just as it finished: the crash above.
    private func start(_ sound: Sound) {
        guard let players = preloaded[sound], !players.isEmpty else { return }
        let voice = nextVoice[sound, default: 0]
        nextVoice[sound] = voice + 1
        let player = players[voice % players.count]
        player.currentTime = 0
        player.play()
    }
}
