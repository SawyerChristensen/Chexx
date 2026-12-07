#if os(iOS)
import AVFoundation
import XCTest
@testable import HexChess

/// The menu's music sits out while the player's own audio plays (Music, Spotify, a podcast) and
/// comes back when it stops. iOS says which with `silenceSecondaryAudioHintNotification`, posted
/// here as iOS posts it. Only a phone playing Spotify shows that iOS does post it.
@MainActor
final class MenuMusicTests: XCTestCase {
    private var audio: AudioManager!

    override func setUp() async throws {
        audio = AudioManager()
        audio.playBackgroundMusic(fileName: "carmen-habanera", fileType: "mp3")
        try await waitUntilMusic(isPlaying: true)
    }

    override func tearDown() async throws {
        audio.stopBackgroundMusic()
        audio = nil
    }

    func testTheMusicStopsWhileThePlayersOwnAudioPlaysAndComesBackAfter() async throws {
        playersAudio(.begin)
        try await waitUntilMusic(isPlaying: false)

        playersAudio(.end)
        try await waitUntilMusic(isPlaying: true)
    }

    func testTheMusicStaysOffOnceAGameStoppedIt() async throws {
        playersAudio(.begin)
        try await waitUntilMusic(isPlaying: false)
        audio.stopBackgroundMusic()

        playersAudio(.end)
        try await Task.sleep(for: .milliseconds(300))
        let isPlaying = await audio.isPlaying()
        XCTAssertFalse(isPlaying, "the music came back over a game")
    }

    func testTheMusicComesBackAfterItWasTurnedOffAndOn() async throws {
        audio.stopBackgroundMusic()
        try await waitUntilMusic(isPlaying: false)

        audio.playBackgroundMusic(fileName: "carmen-habanera", fileType: "mp3")
        try await waitUntilMusic(isPlaying: true)
    }

    private func playersAudio(_ type: AVAudioSession.SilenceSecondaryAudioHintType) {
        NotificationCenter.default.post(
            name: AVAudioSession.silenceSecondaryAudioHintNotification,
            object: AVAudioSession.sharedInstance(),
            userInfo: [AVAudioSessionSilenceSecondaryAudioHintTypeKey: type.rawValue])
    }

    /// Waits up to three seconds, longer than the music takes to fade out.
    private func waitUntilMusic(isPlaying expected: Bool, file: StaticString = #filePath,
                                line: UInt = #line) async throws {
        for _ in 0..<300 {
            if await audio.isPlaying() == expected { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("the music never \(expected ? "started" : "stopped")", file: file, line: line)
        throw TimedOut()
    }
}
#endif
