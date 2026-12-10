// A game: the variant and the moves played, and everything worked out from them: a port of
// `HexChessKit/Core/Game/Game.swift`, `Outcome.swift`, `GameTally.swift` and `Notation.swift`.
//
// Unlike Swift's value type, a `Game` here changes in place: the server keeps one per open game and
// only ever plays forward.

import { Board, fromOf, promotionOf, toOf } from "./board";
import { Rules, kindOf, parseSetup, pieceCode, sideOf } from "./rules";
import { glinski, Kind, type Side, type Variant } from "./variant";

export type OutcomeKind = "checkmate" | "stalemate" | "quietMoveLimit" | "repetition";

/** How a game ended on the board. `winner` is the side that mated, or that left the other without a
 *  move (not a draw in Gliński's game); null for the two draws. */
export interface Outcome {
  kind: OutcomeKind;
  winner: Side | null;
}

export interface MoveRecord {
  move: number;
  /** The piece that moved, as it was before any promotion. */
  piece: number;
  /** The piece taken, or zero. */
  captured: number;
  /** Where the captured piece stood. Only differs from the move's tile en passant. */
  capturedOn: number;
  isCheck: boolean;
  isCheckmate: boolean;
  /** For example "fxg5", "Qe7+" or "k10=Q#". */
  notation: string;
}

export class IllegalMove extends Error {
  constructor(
    readonly move: number,
    /** How many moves had been played. */
    readonly ply: number,
  ) {
    super(`illegal move at ply ${ply}`);
  }
}

/** What has happened so far in a game. Only a function of its moves. */
export class GameTally {
  /** Tiles a piece has landed on. */
  readonly visited = new Set<number>();
  readonly promotions = [0, 0];
  /** Times each side was put in check, not counting checkmate. */
  readonly checks = [0, 0];
  private readonly occurrences = new Map<string, number>();

  constructor(start: Board) {
    this.occurrences.set(start.key(), 1);
  }

  occurrencesOf(board: Board): number {
    return this.occurrences.get(board.key()) ?? 0;
  }

  add(record: MoveRecord, after: Board): void {
    this.visited.add(toOf(record.move));
    if (promotionOf(record.move)) this.promotions[sideOf(record.piece)]++;
    if (record.isCheck && !record.isCheckmate) this.checks[after.side]++;
    // After a capture or pawn move, no earlier position can come back.
    if (after.quietPlies === 0) this.occurrences.clear();
    const key = after.key();
    this.occurrences.set(key, (this.occurrences.get(key) ?? 0) + 1);
  }
}

const rulesByVariant = new Map<string, Rules>();

export function rulesOf(variant: Variant): Rules {
  let rules = rulesByVariant.get(variant.id);
  if (!rules) {
    rules = new Rules(variant);
    rulesByVariant.set(variant.id, rules);
  }
  return rules;
}

export class Game {
  readonly variant: Variant;
  readonly rules: Rules;
  readonly board: Board;
  readonly records: MoveRecord[] = [];
  readonly tally: GameTally;
  /** Null while the game can continue. */
  outcome: Outcome | null;

  constructor(variant: Variant = glinski, start?: { cells: Uint8Array; side: Side }) {
    this.variant = variant;
    this.rules = rulesOf(variant);
    this.board = new Board(this.rules, start?.cells, start?.side);
    this.tally = new GameTally(this.board);
    this.outcome = this.ending();
  }

  /** A game from any position, written like a setup ("Kg1 Qe1"): `Position(_:white:black:)`. For
   *  tests. */
  static from(white: string, black: string, side: Side = 0, variant: Variant = glinski): Game {
    const cells = new Uint8Array(variant.board.cellCount);
    for (const { cell, kind } of parseSetup(white, variant)) cells[cell] = pieceCode(0, kind);
    for (const { cell, kind } of parseSetup(black, variant)) cells[cell] = pieceCode(1, kind);
    return new Game(variant, { cells, side });
  }

  /** Replays a game played under these rules. Throws `IllegalMove` at the first move that isn't. */
  static replaying(moves: number[], variant: Variant = glinski): Game {
    const game = new Game(variant);
    for (const move of moves) game.play(move);
    return game;
  }

  /** Replays a game played by a version of the app whose rules were different, such as 1.x, which
   *  allowed an en passant capture long after the pawn's double step. Moves are trusted, and the
   *  game may have continued past a draw. */
  static trusting(moves: number[], variant: Variant = glinski): Game {
    const game = new Game(variant);
    for (const move of moves) game.playTrusted(move);
    return game;
  }

  get ply(): number {
    return this.records.length;
  }

  get sideToMove(): Side {
    return this.board.side;
  }

  get moves(): number[] {
    return this.records.map((record) => record.move);
  }

  legalMoves(from?: number): number[] {
    return this.board.legalMoves(from);
  }

  isLegal(move: number): boolean {
    return this.outcome === null && this.board.legalMoves(fromOf(move)).includes(move);
  }

  /** Plays a legal move, or throws `IllegalMove` and changes nothing. */
  play(move: number): MoveRecord {
    if (!this.isLegal(move)) throw new IllegalMove(move, this.ply);
    return this.apply(move);
  }

  /** Plays a move from someone whose version of the rules may differ, as `Game.playing(trusting:)`
   *  does: only a piece of the side to move is required, and it may go on past the end. Throws if
   *  the move starts from an empty tile or from the wrong side's piece. */
  playTrusted(move: number): MoveRecord {
    const from = fromOf(move);
    const code = from < this.rules.cellCount ? this.board.cells[from] : 0;
    if (code === 0 || sideOf(code) !== this.board.side || toOf(move) >= this.rules.cellCount) {
      throw new IllegalMove(move, this.ply);
    }
    this.board.allowLateEnPassant(move);
    return this.apply(move);
  }

  private apply(move: number): MoveRecord {
    const board = this.board;
    board.make(move);
    const { moved, captured, capturedOn } = board.lastMade();
    board.forgetUndos();
    const isCheck = board.isInCheck();
    const isCheckmate = isCheck && !board.hasLegalMove();
    const record: MoveRecord = {
      move,
      piece: moved,
      captured,
      capturedOn,
      isCheck,
      isCheckmate,
      notation: this.notation(move, moved, captured !== 0, isCheck, isCheckmate),
    };
    this.records.push(record);
    this.tally.add(record, board);
    this.outcome = this.ending();
    return record;
  }

  private ending(): Outcome | null {
    const board = this.board;
    if (!board.hasLegalMove()) {
      const side = (board.side ^ 1) as Side;
      return board.isInCheck() ? { kind: "checkmate", winner: side } : { kind: "stalemate", winner: side };
    }
    if (this.tally.occurrencesOf(board) >= this.variant.repetitionLimit) return { kind: "repetition", winner: null };
    if (board.quietPlies >= this.variant.quietMoveLimit * 2) return { kind: "quietMoveLimit", winner: null };
    return null;
  }

  /** Two pieces able to reach the same tile are not told apart, as in 1.x. */
  private notation(move: number, piece: number, captures: boolean, check: boolean, mate: boolean): string {
    const board = this.variant.board;
    let text = "";
    if (!this.rules.isPawn[piece]) text += this.letter(kindOf(piece));
    else if (captures) text += board.files[board.file(fromOf(move))];
    if (captures) text += "x";
    text += board.name(toOf(move));
    const promotion = promotionOf(move);
    if (promotion) text += `=${this.letter(promotion)}`;
    if (mate) text += "#";
    else if (check) text += "+";
    return text;
  }

  private letter(kind: number): string {
    return this.variant.pieces.find((k) => k.id === kind)?.letter ?? "?";
  }

  /** A piece's letter, upper case for White: "." for none. */
  pieceLetter(code: number): string {
    if (code === 0) return ".";
    const letter = this.letter(kindOf(code));
    return sideOf(code) === 0 ? letter : letter.toLowerCase();
  }

  /** The board as 1.x's fixtures write it: a letter or "." for each cell, upper case for White. */
  letters(): string {
    let text = "";
    for (const code of this.board.cells) text += this.pieceLetter(code);
    return text;
  }
}

/** What each side scores: from 0 to 1, the two adding up to 1 (`Variant.score(of:for:)`). */
export function scoreOf(side: Side, outcome: Outcome, variant: Variant = glinski): number {
  switch (outcome.kind) {
    case "checkmate":
      return side === outcome.winner ? 1 : 0;
    case "stalemate":
      return side === outcome.winner ? variant.stalemateScore : 1 - variant.stalemateScore;
    default:
      return 0.5;
  }
}

export { Kind };
