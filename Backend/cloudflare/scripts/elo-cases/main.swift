// 10,000 random rating changes worked out by the app's own `Elo.swift`, which `fixtures.sh` compiles
// beside this file: the server's ratings (src/games/elo.ts) must match every one. Swift's `pow` and
// JavaScript's `Math.pow` may differ in the last bit, which matters only within a hair of a half.

var state: UInt64 = 2_026_12_04

/// SplitMix64, as `SeededGenerator` in HexChessKit: the same cases every run.
func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
}

let scores = [0, 0.25, 0.5, 0.75, 1]
var lines: [String] = []
for _ in 0..<10_000 {
    let a = 100 + Int(next() % 2_900)
    // Half the opponents near the player, where most games are played.
    let b = next() % 2 == 0 ? 100 + Int(next() % 2_900) : max(100, a - 200 + Int(next() % 401))
    let score = scores[Int(next() % 5)]
    lines.append("{\"a\":\(a),\"b\":\(b),\"score\":\(score),\"newA\":\(Elo.rating(a, against: b, scoring: score))}")
}
print("[\n" + lines.joined(separator: ",\n") + "\n]")
