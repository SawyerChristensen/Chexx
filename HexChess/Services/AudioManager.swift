//
//  AudioManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 8/9/24.
//

import AVFoundation

/// The menu's background music.
///
/// The audio session and the player are handled on `MenuMusic`, an actor, off the main thread:
/// setting up the session and starting a player can stall the thread they run on, and on the main
/// thread Xcode reports each as an *AVAudioSession Hang Risk*. The calls are made on the main actor
/// and reach `MenuMusic` in that order, so a stop right after a start still stops the music.
final class AudioManager: ObservableObject {
    private let music = MenuMusic()

    func playBackgroundMusic(fileName: String, fileType: String) {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: fileType) else {
            print("Background music file not found: \(fileName).\(fileType)")
            return
        }
        Task { [music] in await music.play(url) }
    }

    func stopBackgroundMusic() {
        Task { [music] in await music.stop() }
    }
}

private actor MenuMusic {
    private var player: AVAudioPlayer?

    func play(_ url: URL) {
        #if canImport(UIKit)
        // Mix with Spotify or a podcast rather than stopping it.
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            print("Failed to set up audio session: \(error)")
        }
        // True while the player is already listening to something: then the menu stays quiet.
        if session.secondaryAudioShouldBeSilencedHint {
            return
        }
        #endif

        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
            player?.volume = 0.2
            player?.play()
        } catch {
            print("Could not load background music file: \(error)")
        }
    }

    func stop() {
        player?.stop()
    }
}
