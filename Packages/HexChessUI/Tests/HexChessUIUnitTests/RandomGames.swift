import HexChessCore

/// Every position of a random game, the start included.
func randomGame(seed: UInt64, plies: Int) -> [Game] {
    var state = seed
    var games = [Game(.glinski)]
    while games.count <= plies, let game = games.last, game.outcome == nil {
        // SplitMix64.
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        let moves = game.position.legalMoves()
        games.append(try! game.playing(moves[Int((value ^ (value >> 31)) % UInt64(moves.count))]).game)
    }
    return games
}
