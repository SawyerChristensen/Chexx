/// Something that happened in a game. Sounds, saves, achievements and network messages each react
/// to these; the rules know about none of them.
public enum GameEvent: Hashable, Sendable {
    case moved(MoveRecord)
    /// Not sent for checkmate, which is an ending.
    case check(Side, from: [Cell])
    case ended(Outcome)
}
