//
//  AudioManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 8/9/24.
//

import AVFoundation
#if os(iOS)
import UIKit
#endif

/// The menu's background music.
///
/// It sits out while the player has audio of their own on (Music, Spotify, a podcast), as Pocket
/// Poker's does: it fades out when theirs starts and back in, where it left off, when theirs stops.
/// iOS says when (`silenceSecondaryAudioHintNotification`), but only to the app in front, so what
/// changed while the app was away is read again as it comes back. The game's sounds
/// (`SoundEffects`) play over theirs either way. A Mac says nothing of the kind, and there the
/// music just plays.
///
/// The audio session and the player are handled on `MenuMusic`, an actor, off the main thread:
/// setting up the session and starting a player can stall the thread they run on, and on the main
/// thread Xcode reports each as an *AVAudioSession Hang Risk*. Every request reaches `MenuMusic`
/// through one stream, in the order it was made, so a stop right after a start still stops the
/// music.
final class AudioManager: ObservableObject {
    private let music = MenuMusic()

    func playBackgroundMusic(fileName: String, fileType: String) {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: fileType) else {
            print("Background music file not found: \(fileName).\(fileType)")
            return
        }
        music.request(.play(url))
    }

    func stopBackgroundMusic() {
        music.request(.stop)
    }

    /// Whether the music is playing and staying on, for the tests: false while it fades out.
    func isPlaying() async -> Bool {
        await music.isPlaying
    }
}

private actor MenuMusic {
    enum Request: Sendable {
        case play(URL)
        case stop
        /// The player's own audio started (true) or stopped (false), as iOS says.
        case playersAudio(isOn: Bool)
        /// The app came back to the front.
        case cameToFront
    }

    private static let volume: Float = 0.2
    /// Out quickly when the player's own audio starts, so the two are not heard over each other
    /// for long; back in gently when it stops.
    private static let fadeOut: TimeInterval = 0.6
    private static let fadeIn: TimeInterval = 1.2

    /// The music wanted, from `play` until `stop`.
    private var track: URL?
    private var isPlayersAudioOn = false
    private var player: AVAudioPlayer?
    /// While the music fades out, before it pauses.
    private var isFadingOut = false
    /// Counts the fades out, and anything that calls one off, so that a pause that comes due
    /// after the music came back in does nothing.
    private var fades = 0
    private let requests: AsyncStream<Request>.Continuation
    /// Hears iOS say the player's own audio started or stopped, and the app come to the front.
    private let listening: Task<Void, Never>?

    var isPlaying: Bool { player?.isPlaying == true && !isFadingOut }

    init() {
        let (stream, requests) = AsyncStream.makeStream(of: Request.self)
        self.requests = requests
        #if os(iOS)
        listening = Task { await listen(telling: requests) }
        #else
        listening = nil
        #endif
        Task { [weak self] in
            for await request in stream {
                await self?.handle(request)
            }
        }
    }

    deinit {
        listening?.cancel()
        requests.finish()
    }

    /// Handles `request` soon after, on this actor. Returns at once.
    nonisolated func request(_ request: Request) {
        requests.yield(request)
    }

    private func handle(_ request: Request) {
        switch request {
        case .play(let url):
            track = url
            setUpSession()
        case .stop:
            track = nil
            fades += 1
            isFadingOut = false
            player?.stop()
            return
        case .playersAudio(let isOn):
            isPlayersAudioOn = isOn
        case .cameToFront:
            guard track != nil else { return }
            // An interruption, a call say, may have left the session off, and iOS tells only an
            // app whose session is on that the player's audio stopped.
            setUpSession()
        }
        guard let track else { return }
        if isPlayersAudioOn {
            fadeOutAndPause()
        } else {
            fadeIn(track)
        }
    }

    /// Mixed with the player's own audio rather than stopping it, and reads whether it is on.
    private func setUpSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            print("Failed to set up audio session: \(error)")
        }
        isPlayersAudioOn = session.secondaryAudioShouldBeSilencedHint
        #endif
    }

    /// Starts `track`, or brings it back in where it paused.
    private func fadeIn(_ track: URL) {
        if player?.url != track {
            player?.stop()
            do {
                player = try AVAudioPlayer(contentsOf: track)
                player?.numberOfLoops = -1
            } catch {
                player = nil
                print("Could not load background music file: \(error)")
            }
        }
        guard let player, !isPlaying else { return }
        fades += 1
        isFadingOut = false
        if !player.isPlaying {
            player.volume = 0
            player.play()
        }
        player.setVolume(Self.volume, fadeDuration: Self.fadeIn)
    }

    private func fadeOutAndPause() {
        guard let player, isPlaying else { return }
        fades += 1
        let fade = fades
        isFadingOut = true
        player.setVolume(0, fadeDuration: Self.fadeOut)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.fadeOut))
            await self?.pause(after: fade)
        }
    }

    private func pause(after fade: Int) {
        guard fade == fades else { return }
        isFadingOut = false
        player?.pause()
    }
}

#if os(iOS)
/// Tells `requests` each time iOS says the player's own audio started or stopped, and each time
/// the app comes to the front, until the task it runs in is cancelled.
private nonisolated func listen(telling requests: AsyncStream<MenuMusic.Request>.Continuation) async {
    await withDiscardingTaskGroup { group in
        group.addTask {
            let hints = NotificationCenter.default.notifications(
                named: AVAudioSession.silenceSecondaryAudioHintNotification)
            for await note in hints {
                guard let raw = note.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt,
                      let type = AVAudioSession.SilenceSecondaryAudioHintType(rawValue: raw) else { continue }
                requests.yield(.playersAudio(isOn: type == .begin))
            }
        }
        group.addTask {
            let returns = NotificationCenter.default.notifications(
                named: UIApplication.didBecomeActiveNotification)
            for await _ in returns {
                requests.yield(.cameToFront)
            }
        }
    }
}
#endif
