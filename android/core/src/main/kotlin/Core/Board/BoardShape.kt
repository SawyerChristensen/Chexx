package com.owlorchard.hexchess

/// One tile of a particular board, as its place in `BoardShape.coordinates`.
///
/// A number, because the CPU handles millions of them a second. Boards may have up to 255 tiles.
///
/// ANDROID: a value class over an `Int`, so a cell costs what a number does. `raw` is the same
/// number as `index` (the Swift's is a byte), and `Cell(raw = …)` is the function below.
@JvmInline
value class Cell(val index: Int) : Comparable<Cell> {
  val raw: Int get() = index

  override fun compareTo(other: Cell): Int = index.compareTo(other.index)

  override fun toString(): String = "Cell($index)"

  companion object
}

/// ANDROID: the Swift's `Cell(raw:)`. The second argument only tells it from `Cell(index = …)`.
@Suppress("UNUSED_PARAMETER", "NOTHING_TO_INLINE")
inline fun Cell(raw: Int, unused: Unit = Unit): Cell = Cell(index = raw)

/// Which tiles a board has, and what they are called.
class BoardShape(coordinates: List<HexCoordinate>, files: String) {
  /// Every tile. A cell's index is its place in this list: file by file, bottom to top.
  val coordinates: List<HexCoordinate>

  /// The letter of each file, left to right.
  val files: List<Char>

  private val cells: Map<HexCoordinate, Int>
  private val firstFile: Int
  private val fileBottoms: IntArray

  /// A board made of any set of tiles whose files have no gaps.
  init {
    val ordered = coordinates.sortedWith(compareBy({ it.q }, { it.r }))
    require(ordered.isNotEmpty() && ordered.size <= 255) { "a board has 1 to 255 tiles" }

    val firstFile = ordered[0].q
    val fileCount = ordered[ordered.size - 1].q - firstFile + 1
    require(files.length == fileCount) { "$fileCount files need $fileCount letters" }

    val bottoms = IntArray(fileCount) { Int.MAX_VALUE }
    val cells = HashMap<HexCoordinate, Int>()
    for ((index, tile) in ordered.withIndex()) {
      bottoms[tile.q - firstFile] = minOf(bottoms[tile.q - firstFile], tile.r)
      cells[tile] = index
    }

    this.coordinates = ordered
    this.files = files.toList()
    this.cells = cells
    this.firstFile = firstFile
    fileBottoms = bottoms
  }

  companion object {
    /// A regular hexagon with `side` tiles along each edge, centred on the grid.
    fun hexagon(side: Int, files: String): BoardShape {
      val reach = side - 1
      val tiles = (-reach..reach).flatMap { q ->
        (maxOf(-reach, -reach - q)..minOf(reach, reach - q)).map { HexCoordinate(q = q, r = it) }
      }
      return BoardShape(coordinates = tiles, files = files)
    }
  }

  val cellCount: Int get() = coordinates.size
  val allCells: List<Cell> get() = coordinates.indices.map { Cell(index = it) }

  fun cell(at: HexCoordinate): Cell? = cells[at]?.let { Cell(index = it) }
  fun coordinate(of: Cell): HexCoordinate = coordinates[of.index]

  /// Zero for the leftmost file.
  fun file(of: Cell): Int = coordinates[of.index].q - firstFile

  /// One for the bottom tile of a file.
  fun rank(of: Cell): Int = coordinates[of.index].r - fileBottoms[file(of = of)] + 1

  /// Which of the three tile colours a cell has. Neighbours always differ.
  fun shade(of: Cell): Int {
    val tile = coordinates[of.index]
    return (((tile.q - tile.r) % 3) + 3) % 3
  }

  // MARK: - Names

  /// For example "g10".
  fun name(of: Cell): String = "${files[file(of = of)]}${rank(of = of)}"

  fun cell(named: CharSequence): Cell? {
    if (named.isEmpty()) return null
    val file = files.indexOf(named[0])
    if (file < 0) return null
    val rank = rankNumber(named.subSequence(1, named.length)) ?: return null
    if (rank < 1) return null
    return cell(at = HexCoordinate(q = firstFile + file, r = fileBottoms[file] + rank - 1))
  }

  /// A whole number as Swift's `Int(_:)` reads one: a sign, then the digits 0 to 9.
  private fun rankNumber(text: CharSequence): Int? {
    val digits = if (text.isNotEmpty() && (text[0] == '+' || text[0] == '-')) text.subSequence(1, text.length) else text
    if (digits.isEmpty() || digits.any { it !in '0'..'9' }) return null
    return text.toString().toIntOrNull()
  }
}
