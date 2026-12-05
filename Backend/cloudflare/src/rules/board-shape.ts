// Which tiles a board has, and what they are called: a port of
// `HexChessKit/Core/Board/BoardShape.swift`. A cell is a tile's place in `coordinates`: file by
// file, bottom to top. Gliński's board has 91, numbered as 1.x numbered them, so the numbers are
// the ones `hexPgn` sends.

import { hex, type Hex } from "./hex";

export class BoardShape {
  readonly coordinates: Hex[];
  readonly files: string;
  readonly cellCount: number;
  private readonly cells = new Map<string, number>();
  private readonly firstFile: number;
  private readonly fileBottoms: number[];

  constructor(coordinates: Hex[], files: string) {
    const ordered = [...coordinates].sort((a, b) => a.q - b.q || a.r - b.r);
    if (!ordered.length || ordered.length > 255) throw new Error("a board has 1 to 255 tiles");
    this.firstFile = ordered[0].q;
    const fileCount = ordered[ordered.length - 1].q - this.firstFile + 1;
    if (files.length !== fileCount) throw new Error(`${fileCount} files need ${fileCount} letters`);
    this.fileBottoms = new Array<number>(fileCount).fill(Number.MAX_SAFE_INTEGER);
    ordered.forEach((tile, index) => {
      const file = tile.q - this.firstFile;
      this.fileBottoms[file] = Math.min(this.fileBottoms[file], tile.r);
      this.cells.set(key(tile), index);
    });
    this.coordinates = ordered;
    this.files = files;
    this.cellCount = ordered.length;
  }

  /** A regular hexagon with `side` tiles along each edge, centred on the grid. */
  static hexagon(side: number, files: string): BoardShape {
    const reach = side - 1;
    const tiles: Hex[] = [];
    for (let q = -reach; q <= reach; q++) {
      for (let r = Math.max(-reach, -reach - q); r <= Math.min(reach, reach - q); r++) tiles.push(hex(q, r));
    }
    return new BoardShape(tiles, files);
  }

  /** The cell at a tile, or -1 off the board. */
  cellAt(tile: Hex): number {
    return this.cells.get(key(tile)) ?? -1;
  }

  coordinate(cell: number): Hex {
    return this.coordinates[cell];
  }

  /** Zero for the leftmost file. */
  file(cell: number): number {
    return this.coordinates[cell].q - this.firstFile;
  }

  /** One for the bottom tile of a file. */
  rank(cell: number): number {
    return this.coordinates[cell].r - this.fileBottoms[this.file(cell)] + 1;
  }

  /** For example "g10". */
  name(cell: number): string {
    return `${this.files[this.file(cell)]}${this.rank(cell)}`;
  }

  /** The cell a name like "g10" names, or -1. */
  cellNamed(name: string): number {
    const file = this.files.indexOf(name[0] ?? "");
    const rank = Number(name.slice(1));
    if (file < 0 || !Number.isInteger(rank) || rank < 1) return -1;
    return this.cellAt(hex(this.firstFile + file, this.fileBottoms[file] + rank - 1));
  }
}

function key(tile: Hex): string {
  return `${tile.q},${tile.r}`;
}
