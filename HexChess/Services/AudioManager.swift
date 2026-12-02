//
//  AudioManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 8/9/24.
//

import AVFoundation
import HexChessUI

/// The menu's background music, and the game's sound effects by file name for the 1.x code that
/// still asks for them that way. The effects themselves are HexChessUI's `SoundEffects`.
class AudioManager: ObservableObject {
    var backgroundMusicPlayer: AVAudioPlayer?
    private let effects = SoundEffects()

    func playBackgroundMusic(fileName: String, fileType: String) {
        #if canImport(UIKit)
        // Configure the session to allow mixing with Spotify/Podcasts
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.ambient, options: .mixWithOthers)
            try audioSession.setActive(true)
        } catch {
            print("Failed to set up audio session: \(error)")
        }

        // Check if other "important" audio is already playing
        // secondaryAudioShouldBeSilencedHint is true if the user is playing music
        if audioSession.secondaryAudioShouldBeSilencedHint {
            //print("User is already playing audio. Game music muted.")
            return
        }
        #endif

        guard let path = Bundle.main.path(forResource: fileName, ofType: fileType) else {
            print("Background music file not found: \(fileName).\(fileType)")
            return
        }
        let url = URL(fileURLWithPath: path)

        do {
            backgroundMusicPlayer = try AVAudioPlayer(contentsOf: url)
            backgroundMusicPlayer?.numberOfLoops = -1
            backgroundMusicPlayer?.volume = 0.2
            backgroundMusicPlayer?.play()
        } catch {
            print("Could not load background music file: \(error)")
        }
    }

    func stopBackgroundMusic() {
        backgroundMusicPlayer?.stop()
    }

    /// Plays one of `SoundEffects.Sound` by its file name, "piece_move" say. The file type is
    /// not needed any more; it is kept so the 1.x call sites read as they did.
    func playSoundEffect(fileName: String, fileType: String) {
        guard let sound = SoundEffects.Sound(rawValue: fileName) else { return }
        effects.play(sound)
    }
}
