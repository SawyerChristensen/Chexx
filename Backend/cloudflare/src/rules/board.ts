// A position being played on in place: a port of `HexChessKit/Core/Rules/Board.swift`,
// `MoveGeneration.swift` and `Attacks.swift`. One implementation of the rules: `Game` asks every
// question of one of these.
//
// A move is a number: `from | to << 8 | promotion << 16`, the promotion a piece kind or zero.

import { noCell, type Rules, sideOf } from "./rules";
import type { Side } from "./variant";

export const moveOf = (from: number, to: number, promotion = 0): number => from | (to << 8) | (promotion << 16);
export const fromOf = (move: number): number => move & 0xff;
export const toOf = (move: number): number => (move >> 8) & 0xff;
export const promotionOf = (move: number): number => move >>> 16;

/** What `unmake` needs, eight numbers a move: the move, the piece that moved (before any
 *  promotion), the piece taken (or zero) and where it stood, the en passant right and the quiet
 *  plies before. */
const undoSize = 8;

export class Board {
  readonly rules: Rules;
  /** A piece code for each cell. */
  readonly cells: Uint8Array;
  private readonly royals = [noCell, noCell];
  /** Zero for White. */
  side: Side = 0;
  /** Moves by either side since a capture or pawn move. */
  quietPlies = 0;
  /** A pawn that just pushed more than one tile, if an enemy pawn attacks a tile it passed over:
   *  the pawn, the tile it passed last, and the one it passed first. */
  epPawn = noCell;
  epPassed = noCell;
  epPassedFirst = noCell;
  private readonly undos: number[] = [];

  constructor(rules: Rules, cells?: Uint8Array, side: Side = 0) {
    this.rules = rules;
    this.cells = new Uint8Array(rules.cellCount);
    if (cells) this.cells.set(cells);
    else for (const { cell, code } of rules.setup) this.cells[cell] = code;
    this.side = side;
    for (let cell = 0; cell < rules.cellCount; cell++) {
      const code = this.cells[cell];
      if (rules.isRoyal[code]) this.royals[sideOf(code)] = cell;
    }
  }

  royalCell(side: Side): number {
    return this.royals[side];
  }

  passes(cell: number): boolean {
    return this.epPawn !== noCell && (this.epPassed === cell || this.epPassedFirst === cell);
  }

  /** Equal for positions with the same pieces, side to move and en passant right: what the
   *  position's hash stands for in Swift, without its rare collisions. */
  key(): string {
    return String.fromCharCode(...this.cells, this.side, this.epPawn);
  }

  // MARK: Making moves

  /** Plays a move the piece on `from` can make, whether or not it leaves its king in check. */
  make(move: number): void {
    const rules = this.rules;
    const cells = this.cells;
    const from = fromOf(move);
    const to = toOf(move);
    const promotion = promotionOf(move);
    const moved = cells[from];
    let captured = cells[to];
    let capturedOn = to;
    const isPawn = rules.isPawn[moved];

    if (isPawn && captured === 0 && this.passes(to) && rules.pawnCaptures[rules.row(moved, from)].includes(to)) {
      capturedOn = this.epPawn;
      captured = cells[capturedOn];
    }
    this.undos.push(move, moved, captured, capturedOn, this.epPawn, this.epPassed, this.epPassedFirst, this.quietPlies);

    const landed = promotion ? promotion | (moved & 0x10) : moved;
    if (captured !== 0) cells[capturedOn] = 0;
    cells[from] = 0;
    cells[to] = landed;
    if (rules.isRoyal[moved]) this.royals[this.side] = to;

    if (this.epPawn !== noCell) this.setEnPassant(noCell, noCell, noCell);
    if (isPawn && captured === 0 && rules.allowsEnPassant[moved]) this.offerEnPassant(moved, from, to);

    this.quietPlies = isPawn || captured !== 0 ? 0 : this.quietPlies + 1;
    this.side = (this.side ^ 1) as Side;
  }

  /** What the last move made did: the piece that moved (before any promotion), the piece it took
   *  (zero for none) and where that stood. */
  lastMade(): { moved: number; captured: number; capturedOn: number } {
    const at = this.undos.length - undoSize;
    return { moved: this.undos[at + 1], captured: this.undos[at + 2], capturedOn: this.undos[at + 3] };
  }

  unmake(): void {
    const u = this.undos;
    const at = u.length - undoSize;
    const move = u[at];
    const moved = u[at + 1];
    const captured = u[at + 2];
    const capturedOn = u[at + 3];
    const from = fromOf(move);
    const to = toOf(move);
    this.side = (this.side ^ 1) as Side;
    this.cells[to] = 0;
    this.cells[from] = moved;
    if (captured !== 0) this.cells[capturedOn] = captured;
    if (this.rules.isRoyal[moved]) this.royals[this.side] = from;
    this.epPawn = u[at + 4];
    this.epPassed = u[at + 5];
    this.epPassedFirst = u[at + 6];
    this.quietPlies = u[at + 7];
    u.length = at;
  }

  /** Forgets how to unmake the moves so far: a game that only goes forward keeps nothing. */
  forgetUndos(): void {
    this.undos.length = 0;
  }

  // MARK: En passant

  /** Notes a long push, but only if it could be captured. Otherwise two identical positions would
   *  count as different and a repeated position would be missed. */
  private offerEnPassant(pawn: number, from: number, to: number): void {
    const rules = this.rules;
    const firstRow = rules.row(pawn, from) * rules.pathsPerPawn;
    for (let path = 0; path < rules.pathsPerPawn; path++) {
      const tiles = rules.pawnPaths[firstRow + path];
      const steps = tiles.indexOf(to);
      if (steps <= 0) continue;
      const first = tiles[0];
      const last = tiles[steps - 1];
      const enemy = (this.side ^ 1) as Side;
      if (this.isAttackedByPawns(first, enemy) || (last !== first && this.isAttackedByPawns(last, enemy))) {
        this.setEnPassant(to, last, first);
      }
      return;
    }
  }

  setEnPassant(pawn: number, passed: number, passedFirst: number): void {
    this.epPawn = pawn;
    this.epPassed = passed;
    this.epPassedFirst = passedFirst;
  }

  private isAttackedByPawns(cell: number, side: Side): boolean {
    const rules = this.rules;
    for (const code of rules.steppers[side]) {
      if (!rules.allowsEnPassant[code]) continue;
      for (const from of rules.stepsTo[rules.row(code, cell)]) if (this.cells[from] === code) return true;
    }
    return false;
  }

  // MARK: Generating moves

  /** Adds every move of the side to move, including those that leave its king in check. */
  addMoves(moves: number[]): void {
    for (let cell = 0; cell < this.rules.cellCount; cell++) {
      const code = this.cells[cell];
      if (code !== 0 && sideOf(code) === this.side) this.addMovesFrom(cell, code, moves);
    }
  }

  /** Adds the moves of the piece on one tile, whoever it belongs to. */
  addMovesFrom(cell: number, code: number, moves: number[]): void {
    const rules = this.rules;
    const cells = this.cells;
    if (rules.isPawn[code]) {
      this.addPawnMoves(cell, code, moves);
      return;
    }
    const mine = sideOf(code);
    let slides = rules.slides[code];
    const firstRay = cell * rules.directionCount;
    while (slides !== 0) {
      const direction = 31 - Math.clz32(slides & -slides);
      for (const tile of rules.rays[firstRay + direction]) {
        const target = cells[tile];
        if (target === 0) {
          moves.push(cell | (tile << 8));
          continue;
        }
        if (sideOf(target) !== mine) moves.push(cell | (tile << 8));
        break;
      }
      slides &= slides - 1;
    }
    for (const tile of rules.leaps[rules.row(code, cell)]) {
      const target = cells[tile];
      if (target === 0 || sideOf(target) !== mine) moves.push(cell | (tile << 8));
    }
  }

  private addPawnMoves(cell: number, code: number, moves: number[]): void {
    const rules = this.rules;
    const cells = this.cells;
    const row = rules.row(code, cell);
    for (let path = 0; path < rules.pathsPerPawn; path++) {
      for (const tile of rules.pawnPaths[row * rules.pathsPerPawn + path]) {
        if (cells[tile] !== 0) break;
        this.addPawnMove(cell, tile, rules.promotes[rules.row(code, tile)], moves);
      }
    }
    for (const tile of rules.pawnCaptures[row]) {
      const target = cells[tile];
      const canCapture = target !== 0 ? sideOf(target) !== sideOf(code) : this.passes(tile) && sideOf(code) === this.side;
      if (canCapture) this.addPawnMove(cell, tile, rules.promotes[rules.row(code, tile)], moves);
    }
  }

  private addPawnMove(from: number, to: number, promotes: boolean, moves: number[]): void {
    if (!promotes) {
      moves.push(from | (to << 8));
      return;
    }
    for (const kind of this.rules.promotionChoices) moves.push(from | (to << 8) | (kind << 16));
  }

  // MARK: Legal moves

  isLegal(move: number): boolean {
    this.make(move);
    const legal = !this.leftKingInCheck();
    this.unmake();
    return legal;
  }

  /** Legal moves of the side to move, or of the piece on one tile if it is theirs. */
  legalMoves(from?: number): number[] {
    const moves: number[] = [];
    if (from === undefined) this.addMoves(moves);
    else {
      const code = this.cells[from];
      if (code !== 0 && sideOf(code) === this.side) this.addMovesFrom(from, code, moves);
    }
    return moves.filter((move) => this.isLegal(move));
  }

  hasLegalMove(): boolean {
    const moves: number[] = [];
    this.addMoves(moves);
    return moves.some((move) => this.isLegal(move));
  }

  // MARK: Check

  /** Whether the side that just moved left its own king to be captured. */
  leftKingInCheck(): boolean {
    return this.isAttacked(this.royals[this.side ^ 1], this.side);
  }

  isInCheck(): boolean {
    return this.isAttacked(this.royals[this.side], (this.side ^ 1) as Side);
  }

  isAttacked(cell: number, attacker: Side): boolean {
    if (cell === noCell) return false;
    const rules = this.rules;
    const cells = this.cells;
    const firstRay = cell * rules.directionCount;
    for (let direction = 0; direction < rules.directionCount; direction++) {
      for (const tile of rules.rays[firstRay + direction]) {
        const code = cells[tile];
        if (code === 0) continue;
        if (sideOf(code) === attacker && (rules.slidesSeenFrom[code] & (1 << direction)) !== 0) return true;
        break;
      }
    }
    for (const code of rules.steppers[attacker]) {
      for (const tile of rules.stepsTo[rules.row(code, cell)]) if (cells[tile] === code) return true;
    }
    return false;
  }

  /** If a pawn captures onto an empty tile, makes the enemy pawn just past that tile capturable:
   *  1.x allowed an en passant capture long after the pawn's double step (`Game.swift`,
   *  `allowLateEnPassant`). Only for replaying 1.x's games and for shadow mode. */
  allowLateEnPassant(move: number): void {
    const rules = this.rules;
    const from = fromOf(move);
    const to = toOf(move);
    const code = this.cells[from];
    if (!rules.isPawn[code] || this.cells[to] !== 0 || this.passes(to) || !rules.pawnCaptures[rules.row(code, from)].includes(to)) return;
    for (const enemy of rules.steppers[sideOf(code) ^ 1]) {
      if (!rules.isPawn[enemy]) continue;
      const paths = rules.row(enemy, to) * rules.pathsPerPawn;
      for (let path = paths; path < paths + rules.pathsPerPawn; path++) {
        const pawn = rules.pawnPaths[path][0];
        if (pawn === undefined || this.cells[pawn] !== enemy) continue;
        this.setEnPassant(pawn, to, to);
        return;
      }
    }
  }
}

/** How many ways the next `depth` moves can be played. Any change to it is a change to the rules. */
export function perft(board: Board, depth: number): number {
  if (depth === 0) return 1;
  const moves: number[] = [];
  board.addMoves(moves);
  let nodes = 0;
  for (const move of moves) {
    board.make(move);
    if (!board.leftKingInCheck()) nodes += depth === 1 ? 1 : perft(board, depth - 1);
    board.unmake();
  }
  return nodes;
}

