/// One tile of a particular board, as its place in `BoardShape.coordinates`.
///
/// A byte, because the CPU handles millions of them a second. Boards may have up to 255 tiles.
public struct Cell: Hashable, Comparable, Sendable {
    package let raw: UInt8

    package init(raw: UInt8) { self.raw = raw }
    public init(index: Int) { raw = UInt8(index) }

    public var index: Int { Int(raw) }

    public static func < (a: Cell, b: Cell) -> Bool { a.raw < b.raw }
}

/// Which tiles a board has, and what they are called.
public struct BoardShape: Sendable {
    /// Every tile. A cell's index is its place in this list: file by file, bottom to top.
    public let coordinates: [HexCoordinate]
    /// The letter of each file, left to right.
    public let files: [Character]

    private let cells: [HexCoordinate: Cell]
    private let firstFile: Int
    private let fileBottoms: [Int]

    /// A board made of any set of tiles whose files have no gaps.
    public init(coordinates: [HexCoordinate], files: String) {
        let ordered = coordinates.sorted { ($0.q, $0.r) < ($1.q, $1.r) }
        precondition(!ordered.isEmpty && ordered.count <= 255, "a board has 1 to 255 tiles")

        let firstFile = ordered[0].q
        let fileCount = ordered[ordered.count - 1].q - firstFile + 1
        precondition(files.count == fileCount, "\(fileCount) files need \(fileCount) letters")

        var bottoms = Array(repeating: Int.max, count: fileCount)
        var cells: [HexCoordinate: Cell] = [:]
        for (index, tile) in ordered.enumerated() {
            bottoms[tile.q - firstFile] = min(bottoms[tile.q - firstFile], tile.r)
            cells[tile] = Cell(index: index)
        }

        self.coordinates = ordered
        self.files = Array(files)
        self.cells = cells
        self.firstFile = firstFile
        fileBottoms = bottoms
    }

    /// A regular hexagon with `side` tiles along each edge, centred on the grid.
    public static func hexagon(side: Int, files: String) -> BoardShape {
        let reach = side - 1
        let tiles = (-reach...reach).flatMap { q in
            (max(-reach, -reach - q)...min(reach, reach - q)).map { HexCoordinate(q: q, r: $0) }
        }
        return BoardShape(coordinates: tiles, files: files)
    }

    public var cellCount: Int { coordinates.count }
    public var allCells: [Cell] { coordinates.indices.map(Cell.init(index:)) }

    public func cell(at tile: HexCoordinate) -> Cell? { cells[tile] }
    public func coordinate(of cell: Cell) -> HexCoordinate { coordinates[cell.index] }

    /// Zero for the leftmost file.
    public func file(of cell: Cell) -> Int { coordinates[cell.index].q - firstFile }

    /// One for the bottom tile of a file.
    public func rank(of cell: Cell) -> Int {
        coordinates[cell.index].r - fileBottoms[file(of: cell)] + 1
    }

    /// Which of the three tile colours a cell has. Neighbours always differ.
    public func shade(of cell: Cell) -> Int {
        let tile = coordinates[cell.index]
        return (((tile.q - tile.r) % 3) + 3) % 3
    }

    // MARK: - Names

    /// For example "g10".
    public func name(of cell: Cell) -> String {
        "\(files[file(of: cell)])\(rank(of: cell))"
    }

    public func cell(named name: some StringProtocol) -> Cell? {
        guard let letter = name.first,
              let file = files.firstIndex(of: letter),
              let rank = Int(name.dropFirst()), rank >= 1 else { return nil }
        return cells[HexCoordinate(q: firstFile + file, r: fileBottoms[file] + rank - 1)]
    }
}
