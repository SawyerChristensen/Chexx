import Foundation

/// What two devices playing nearby, over Bluetooth, say to each other (`NearbyMatch` in the app).
///
/// JSON, so that a later version can add to it and this one skips whatever it does not know. 1.x
/// never plays nearby, so nothing here has to be as 1.x wrote it.
public struct NearbyMessage: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Who the sender is and whom they have chosen to play, said to everyone in reach.
        case hello
        /// Every move of the game so far, for the sender's partner.
        case moves
        /// The sender's photo, for their partner.
        case photo
        /// The sender gives the game up, after every move of the game so far, which it carries
        /// as `moves` does.
        case resign
        /// The sender has stopped looking, or left the game.
        case bye
    }

    public var kind: Kind
    /// The sender's token: random, and new each time they look for someone.
    public var sender: String
    /// In a hello: its place among the sender's hellos, counting from 1, so that one heard late,
    /// or twice, is known for what it is.
    public var number: Int?
    /// In a hello, the device the sender has chosen to play, if any; otherwise the one it is for.
    public var partner: String?
    /// In a hello: the `number` of the partner's last hello the sender has heard, if that hello
    /// chose the sender too.
    public var seen: Int?
    /// In a hello: the sender and its partner are playing, so the others leave them out.
    public var paired: Bool?
    /// In a hello: the name the sender goes by, if they have one, ending in their flag where they
    /// have one (`Country.name` in the app).
    public var name: String?
    /// In a hello: the variant the sender would play (`Variant.ID`), and every variant they can.
    public var variant: String?
    public var variants: [String]?
    /// In `moves` and `resign`, as `MoveText` writes them, in the game's variant.
    public var moves: [String]?
    /// In `photo`, a small JPEG of the sender, of `photoLimit` bytes at most.
    public var photo: Data?

    /// The most a photo may be. A phone's are about 3 KB, a couple of dozen pieces.
    public static let photoLimit = 8 * 1024

    public init(
        _ kind: Kind, from sender: String, number: Int? = nil, partner: String? = nil, seen: Int? = nil,
        paired: Bool? = nil, name: String? = nil, variant: String? = nil, variants: [String]? = nil,
        moves: [String]? = nil, photo: Data? = nil
    ) {
        self.kind = kind
        self.sender = sender
        self.number = number
        self.partner = partner
        self.seen = seen
        self.paired = paired
        self.name = name
        self.variant = variant
        self.variants = variants
        self.moves = moves
        self.photo = photo
    }

    /// Nil if it is not a message, or of a kind this version does not know.
    public init?(_ data: Data) {
        guard let message = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = message
    }

    public var data: Data {
        // Strings, numbers and data, which always encode.
        (try? JSONEncoder().encode(self)) ?? Data()
    }
}

/// A message cut into pieces small enough for one Bluetooth write or notification, and put back
/// together where it lands. Each piece starts with three bytes: the message's number, which wraps
/// round, the piece's place in it, and how many pieces it has.
public enum NearbyPieces {
    static let headerLength = 3

    /// - Parameter limit: the most bytes a piece may have, its header included.
    public static func split(_ data: Data, number: UInt8, limit: Int) -> [Data] {
        let room = max(1, limit - headerLength)
        let chunks = stride(from: 0, to: max(data.count, 1), by: room).map { start in
            data.subdata(in: start..<min(start + room, data.count))
        }
        guard chunks.count <= Int(UInt8.max) else { return [] }
        return chunks.enumerated().map { index, chunk in
            Data([number, UInt8(index), UInt8(chunks.count)]) + chunk
        }
    }

    /// The pieces heard from one device so far, put back together as they complete a message.
    public struct Assembly: Sendable {
        private var number: UInt8?
        private var pieces: [UInt8: Data] = [:]
        private var count = 0

        public init() {}

        /// The whole message, once this was its last missing piece. A piece of a new message
        /// drops whatever was left of the one before.
        public mutating func add(_ piece: Data) -> Data? {
            let bytes = [UInt8](piece.prefix(headerLength))
            guard bytes.count == headerLength, bytes[1] < bytes[2] else { return nil }
            if number != bytes[0] || count != Int(bytes[2]) {
                number = bytes[0]
                count = Int(bytes[2])
                pieces = [:]
            }
            pieces[bytes[1]] = piece.dropFirst(headerLength)
            guard pieces.count == count else { return nil }
            let message = (0..<count).reduce(into: Data()) { $0 += pieces[UInt8($1)] ?? Data() }
            number = nil
            pieces = [:]
            return message
        }
    }
}
