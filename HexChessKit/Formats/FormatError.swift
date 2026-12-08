/// Why saved or received data could not be read.
public enum FormatError: Error, Hashable, Sendable {
    case notASavedGame
    /// Written by a newer version of the app.
    case newerFormat(Int)
    case unknownVariant(String)
    case unreadableMove(String)
    case notAPuzzleFile
    /// Not a finished game's link (`SharedGame`), or not a whole one.
    case notASharedGame
    /// A shared game's moves leave it still going: its link was cut short.
    case unfinishedGame
}
