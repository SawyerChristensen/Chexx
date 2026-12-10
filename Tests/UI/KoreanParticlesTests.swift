import Foundation
import Testing
@testable import HexChessUI

/// Korean's particles in a sentence a piece's name and a tile are put into (`KoreanParticles`).
struct KoreanParticlesTests {
    @Test func eachParticleIsTheOneItsWordTakes() {
        #expect(KoreanParticles.resolved("비숍이(가) h8의 룩을(를) 잡았음") == "비숍이 h8의 룩을 잡았음")
        #expect(KoreanParticles.resolved("나이트이(가) f10의 나이트을(를) 잡았음") == "나이트가 f10의 나이트를 잡았음")
        // Whichever form a translator writes first.
        #expect(KoreanParticles.resolved("퀸가(이) 폰를(을)") == "퀸이 폰을")
        #expect(KoreanParticles.resolved("나이트은(는) 비숍와(과) 나이트과(와)") == "나이트는 비숍과 나이트와")
    }

    @Test func toATileItIsTheOneItsNumberTakes() {
        // 팔, 일 and 칠 end in ㄹ, which takes 로 as a vowel does; 십, 삼 and 육 take 으로.
        let read = ["h8": "로", "k11": "로", "c7": "로", "c2": "로", "f10": "으로", "e3": "으로", "b6": "으로"]
        for (tile, particle) in read {
            #expect(KoreanParticles.resolved("\(tile)(으)로 이동") == "\(tile)\(particle) 이동")
        }
        // Not after a word, nor after the ㄹ of 일 when it is a syllable's.
        #expect(KoreanParticles.resolved("룩이(가) 칠(으)로") == "룩이 칠로")
        #expect(KoreanParticles.resolved("킹(으)로") == "킹으로")
    }

    @Test func aPairAfterWhatItCannotReadStaysAsWritten() {
        #expect(KoreanParticles.resolved("(으)로") == "(으)로")
        #expect(KoreanParticles.resolved("Hex이(가)") == "Hex이(가)")
    }

    @Test func otherLanguagesAreAsTheyWere() {
        for words in ["Bishop took pawn on k7", "Kuningatar löi: Kuningatar (f10)", "Ձեր հերթն է (f10)"] {
            #expect(KoreanParticles.resolved(words) == words)
        }
    }

    /// The Korean strings as they ship, with Korean's piece names.
    @Test func koreanMoveLinesReadAsKoreanWritesThem() throws {
        let path = try #require(Bundle.module.path(forResource: "ko", ofType: "lproj"))
        let korean = try #require(Bundle(path: path))
        func string(_ key: String) -> String { korean.localizedString(forKey: key, value: nil, table: nil) }

        let took = String(format: string("%@ took %@ on %@"), string("piece_knight"), string("piece_bishop"), "f10")
        #expect(KoreanParticles.resolved(took) == "나이트가 f10의 비숍을 잡았음")
        let moved = String(format: string("%@ to %@"), string("piece_rook"), "h8")
        #expect(KoreanParticles.resolved(moved) == "룩이 h8로 이동했음")
        let knight = String(format: string("%@ to %@"), string("piece_knight"), "f10")
        #expect(KoreanParticles.resolved(knight) == "나이트가 f10으로 이동했음")
    }
}
