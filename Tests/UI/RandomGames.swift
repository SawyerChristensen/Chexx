import HexChessCore

/// Every position of a random game, the start included.
func randomGame(seed: UInt64, plies: Int) -> [Game] {
    var random = SeededGenerator(seed: seed)
    var games = [Game(.glinski)]
    while games.count <= plies, let game = games.last, game.outcome == nil,
          let move = game.position.legalMoves().randomElement(using: &random) {
        games.append(try! game.playing(move).game)
    }
    return games
}
