// A variant compiled into tables, once, so that making moves is only table lookups: a port of
// `HexChessKit/Core/Rules/CompiledPieces.swift` and `Rules.swift`, kept line for line close so the
// two can be read side by side.
//
// A piece is a code: its kind in the low four bits, then one bit for Black; zero is an empty tile
// (`PieceCode.swift`). Tables about a piece on a tile have one row per `row(code, cell)`.

import { mirrored, negated, plus, same, type Hex } from "./hex";
import type { PawnMovement, PieceKind, Side, Variant } from "./variant";

/** One more than the largest piece code. */
export const codeCount = 32;
/** Stands for "no tile" where a cell is stored as a byte. */
export const noCell = 255;

export const sideOf = (code: number): Side => (code >> 4) as Side;
export const kindOf = (code: number): number => code & 0x0f;
export const pieceCode = (side: Side, kind: number): number => kind | (side << 4);

export class Rules {
  readonly variant: Variant;
  readonly cellCount: number;
  /** Every direction any piece slides in, and its opposite. */
  readonly directions: Hex[];
  readonly directionCount: number;
  /** The tiles from a cell to the edge. Row: cell × directionCount + direction. */
  readonly rays: Uint8Array[] = [];
  /** By code: a bit for each direction the piece slides in. */
  readonly slides = new Uint32Array(codeCount);
  /** By code: a bit for each direction in which to look to find the piece attacking you. */
  readonly slidesSeenFrom = new Uint32Array(codeCount);
  readonly leaps: Uint8Array[];
  readonly pawnCaptures: Uint8Array[];
  /** The tiles a pawn may push over, nearest first. Row: row(code, cell) × pathsPerPawn + path. */
  readonly pawnPaths: Uint8Array[];
  readonly pathsPerPawn: number;
  readonly isPawn: boolean[] = new Array(codeCount).fill(false);
  readonly allowsEnPassant: boolean[] = new Array(codeCount).fill(false);
  /** By side: the pieces that leap or capture as pawns. */
  readonly steppers: number[][] = [[], []];
  /** Where a leaper or pawn could attack a cell from. */
  readonly stepsTo: Uint8Array[];
  /** By row: whether a pawn arriving on the tile promotes. */
  readonly promotes: boolean[];
  readonly promotionChoices: number[];
  readonly isRoyal: boolean[];
  /** Both armies: White's as written, Black's mirrored. */
  readonly setup: { cell: number; code: number }[];

  constructor(variant: Variant) {
    const { board, pieces } = variant;
    this.variant = variant;
    this.cellCount = board.cellCount;
    this.directions = directionsOf(pieces, variant.setup.black);
    this.directionCount = this.directions.length;
    if (this.directionCount > 32) throw new Error("at most 32 slide directions");
    this.pathsPerPawn = Math.max(0, ...pieces.map((k) => (k.movement.kind === "pawn" ? k.movement.pawn.pushes.length : 0)));

    const rows = codeCount * board.cellCount;
    const empty = () => Array.from({ length: rows }, () => new Uint8Array(0));
    this.leaps = empty();
    this.pawnCaptures = empty();
    this.stepsTo = empty();
    this.pawnPaths = Array.from({ length: rows * this.pathsPerPawn }, () => new Uint8Array(0));

    for (let cell = 0; cell < board.cellCount; cell++) {
      for (const direction of this.directions) this.rays.push(this.ray(cell, direction, Infinity));
    }
    for (const kind of pieces) {
      for (const side of [0, 1] as Side[]) this.compile(kind, side);
    }
    this.promotes = this.promotionTiles();
    this.promotionChoices = [...variant.promotionChoices];
    this.isRoyal = Array.from({ length: codeCount }, (_, code) => pieces.some((k) => k.isRoyal && k.id === kindOf(code)));
    this.setup = this.army();

    for (const side of [0, 1] as Side[]) {
      const royals = this.setup.filter((p) => sideOf(p.code) === side && this.isRoyal[p.code]);
      if (royals.length !== 1) throw new Error("each side needs exactly one royal piece");
    }
  }

  row(code: number, cell: number): number {
    return code * this.cellCount + cell;
  }

  private compile(kind: PieceKind, side: Side): void {
    const code = pieceCode(side, kind.id);
    const movement = kind.movement;
    if (movement.kind === "steps") {
      for (const step of movement.slides.map((s) => this.facing(s, side))) {
        this.slides[code] |= 1 << this.directionIndex(step);
        this.slidesSeenFrom[code] |= 1 << this.directionIndex(negated(step));
      }
      if (movement.leaps.length) this.steppers[side].push(code);
      for (let cell = 0; cell < this.cellCount; cell++) {
        this.leaps[this.row(code, cell)] = this.targets(movement.leaps, cell, side);
        this.stepsTo[this.row(code, cell)] = this.targets(movement.leaps.map(negated), cell, side);
      }
      return;
    }
    const pawn = movement.pawn;
    this.isPawn[code] = true;
    this.allowsEnPassant[code] = pawn.enPassant;
    this.steppers[side].push(code);
    const longPushes = this.longPushes(pawn, side);
    for (let cell = 0; cell < this.cellCount; cell++) {
      this.pawnCaptures[this.row(code, cell)] = this.targets(pawn.captures, cell, side);
      this.stepsTo[this.row(code, cell)] = this.targets(pawn.captures.map(negated), cell, side);
      pawn.pushes.forEach((push, path) => {
        this.pawnPaths[this.row(code, cell) * this.pathsPerPawn + path] = this.ray(cell, this.facing(push, side), longPushes.get(cell) ?? 1);
      });
    }
  }

  /** Gliński's promotion zone, `.endOfFile`: any tile a pawn cannot push on from. */
  private promotionTiles(): boolean[] {
    const result = new Array<boolean>(codeCount * this.cellCount).fill(false);
    for (let code = 0; code < codeCount; code++) {
      if (!this.isPawn[code]) continue;
      for (let cell = 0; cell < this.cellCount; cell++) {
        let atEnd = true;
        for (let path = 0; path < this.pathsPerPawn; path++) {
          if (this.pawnPaths[this.row(code, cell) * this.pathsPerPawn + path].length) atEnd = false;
        }
        result[this.row(code, cell)] = atEnd;
      }
    }
    return result;
  }

  // MARK: Geometry

  private directionIndex(step: Hex): number {
    const index = this.directions.findIndex((d) => same(d, step));
    if (index < 0) throw new Error("a slide in no known direction");
    return index;
  }

  /** A direction written from White's side, as `side` sees it. */
  private facing(step: Hex, side: Side): Hex {
    return side === 0 ? step : mirrored(this.variant.setup.black, step);
  }

  /** A tile named from White's side, as `side` sees it. */
  private tile(name: string, side: Side): number {
    const board = this.variant.board;
    const cell = board.cellNamed(name);
    if (cell < 0) throw new Error(`no tile ${name}`);
    return side === 0 ? cell : board.cellAt(mirrored(this.variant.setup.black, board.coordinate(cell)));
  }

  private longPushes(pawn: PawnMovement, side: Side): Map<number, number> {
    const result = new Map<number, number>();
    for (const [name, steps] of Object.entries(pawn.longPushes)) {
      if (steps > 3) throw new Error("a pawn pushes at most three tiles");
      const cell = this.tile(name, side);
      if (cell >= 0) result.set(cell, steps);
    }
    return result;
  }

  private targets(steps: Hex[], cell: number, side: Side): Uint8Array {
    const board = this.variant.board;
    const result: number[] = [];
    for (const step of steps) {
      const target = board.cellAt(plus(board.coordinate(cell), this.facing(step, side)));
      if (target >= 0) result.push(target);
    }
    return Uint8Array.from(result);
  }

  private ray(cell: number, direction: Hex, limit: number): Uint8Array {
    const board = this.variant.board;
    const result: number[] = [];
    let tile = plus(board.coordinate(cell), direction);
    for (let next = board.cellAt(tile); result.length < limit && next >= 0; next = board.cellAt(tile)) {
      result.push(next);
      tile = plus(tile, direction);
    }
    return Uint8Array.from(result);
  }

  /** Both armies, as cells and codes: `Setup.pieces(of:on:)`. */
  private army(): { cell: number; code: number }[] {
    const board = this.variant.board;
    const white = parseSetup(this.variant.setup.white, this.variant);
    const black = white.map(({ cell, kind }) => {
      const mirror = board.cellAt(mirrored(this.variant.setup.black, board.coordinate(cell)));
      if (mirror < 0) throw new Error(`${board.name(cell)} has no mirror image`);
      return { cell: mirror, code: pieceCode(1, kind) };
    });
    return [...white.map(({ cell, kind }) => ({ cell, code: pieceCode(0, kind) })), ...black];
  }
}

/** Reads a list like "Kg1 Qe1". */
export function parseSetup(text: string, variant: Variant): { cell: number; kind: number }[] {
  return text
    .split(" ")
    .filter(Boolean)
    .map((word) => {
      const kind = variant.pieces.find((k) => k.letter === word[0]);
      const cell = variant.board.cellNamed(word.slice(1));
      if (!kind || cell < 0) throw new Error(`${word} is not a piece on a tile`);
      return { cell, kind: kind.id };
    });
}

/** Every direction any piece slides in, and its opposite. */
function directionsOf(pieces: PieceKind[], mirror: Variant["setup"]["black"]): Hex[] {
  const result: Hex[] = [];
  for (const kind of pieces) {
    if (kind.movement.kind !== "steps") continue;
    for (const slide of kind.movement.slides) {
      for (const step of [slide, negated(slide), mirrored(mirror, slide), negated(mirrored(mirror, slide))]) {
        if (!result.some((d) => same(d, step))) result.push(step);
      }
    }
  }
  return result;
}
