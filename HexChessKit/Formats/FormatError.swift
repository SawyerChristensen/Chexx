/// Why saved or received data could not be read.
public enum FormatError: Error, Hashable, Sendable {
    case notASavedGame
    /// Written by a newer version of the app.
    case newerFormat(Int)
    case unknownVariant(String)
    case unreadableMove(String)
    case notAPuzzleFile
}
