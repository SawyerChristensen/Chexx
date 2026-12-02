import AVFoundation

/// The game's short sounds, played from this package's own files, so the app and the iMessage app
/// play the same ones and neither reaches for `Bundle.main`.
///
/// A move and a check each have two voices, played in turn, because the check sound comes right
/// after the move's and a single voice would cut one of them off.
public final class SoundEffects {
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

    public init() {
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

    public func play(_ sound: Sound) {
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
