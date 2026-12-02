import Testing
@testable import HexChessUI

/// Every sound the game plays has its file in the package. A missing one would not fail anything
/// else: `SoundEffects` plays nothing in its place.
struct SoundEffectsTests {
    @Test(arguments: SoundEffects.Sound.allCases)
    func everySoundHasItsFile(sound: SoundEffects.Sound) {
        #expect(sound.url != nil, "\(sound.rawValue)")
    }
}
