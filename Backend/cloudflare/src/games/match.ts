// One online game, as the server referees it (CLOUDFLARE_PLAN.md §2.2, §5): the seats, the moves,
// whose turn it is, and the end. Pure: `GameObject` keeps it, stores it and tells the sockets; this
// decides. Time comes in as an argument.
//
// The maker sits as Black and the one who joins as White, who moves first, as in 1.x
// (`OnlineLobby`); Random Match seats the first to come as Black.

import { Game, scoreOf, type OutcomeKind } from "../rules/game";
import { decodeMove, encodeMove } from "../rules/hexpgn";
import type { Side } from "../rules/variant";

export type Color = "white" | "black";
export const colorOf = (side: Side): Color => (side === 0 ? "white" : "black");
export const sideOf = (color: Color): Side => (color === "white" ? 0 : 1);

export interface Seat {
  id: string;
  name: string;
  country: string;
  avatar: string | null;
  /** The rating as the game started; null for a guest, who has none. */
  rating: number | null;
}

/** How a game ended: on the board; by a player giving it up (`winner` is the other) or the two
 *  agreeing a draw; by nobody moving for 90 days; or, in shadow mode, by an app saying it had ended
 *  where the server's rules said it had not. */
export type EndKind = OutcomeKind | "resignation" | "agreement" | "abandoned" | "disputed";

/** The ends the rules give, which an app's own rules may see differently (shadow mode). The others
 *  are made here, and no app can have seen another. */
const isOnTheBoard = (kind: EndKind): kind is OutcomeKind => kind === "checkmate" || kind === "stalemate" || kind === "quietMoveLimit" || kind === "repetition";

/** After offering a draw, a player waits until this many more moves have been played to offer
 *  another: a move each. */
export const movesBetweenOffers = 2;

export interface End {
  kind: EndKind;
  winner: Color | null;
  /** How many moves had been played. */
  ply: number;
}

export interface Ratings {
  black: { before: number; after: number };
  white: { before: number; after: number };
}

export interface MatchRecord {
  /** The game's own id: its code is used again once it is gone. */
  id: string;
  code: string;
  created: number;
  started: number | null;
  ended: number | null;
  black: Seat;
  white: Seat | null;
  status: "waiting" | "playing" | "over";
  /** Made by Random Match, between strangers: the app shows neither player's photo. Missing from
   *  games stored before it was kept, which were all made with a code. */
  random?: boolean;
  end: End | null;
  /** Shadow mode found the server's rules and an app's at odds: the game is not rated. */
  disagreed: boolean;
  /** Null until the result is in D1. */
  rated: boolean | null;
  ratings: Ratings | null;
  /** In shadow mode, the end each app said it saw. */
  reports: Partial<Record<Color, string>>;
  lastMove: number | null;
  /** Who has offered a draw that stands: the other player has neither answered nor moved. Missing
   *  from games stored before a draw could be offered, as `drawOffered` is. */
  drawOffer?: Color | null;
  /** How many moves had been played when each player last offered a draw. */
  drawOffered?: Partial<Record<Color, number>>;
}

export interface PlayedMove {
  ply: number;
  /** As the wire has it: two whole numbers. */
  move: [number, number];
  at: number;
  /** Played on trust in shadow mode, though the server's rules refused it. */
  trusted: boolean;
}

export type MoveResult =
  /** `offerLapsed`: the mover had been offered a draw, and moving declined it. */
  | { kind: "played"; played: PlayedMove; ended: boolean; offerLapsed: boolean; disagreement?: string }
  | { kind: "repeat" }
  | { kind: "refused"; reason: "notPlaying" | "notYourGame" | "notYourTurn" | "ply" | "unreadable" | "illegal"; disagreement?: string };

/** What came of a resignation, or of a draw offered, accepted or declined: the game `ended`, an
 *  offer now stands (`offered`) or no longer does (`declined`), or nothing changed (`repeat`: a
 *  retry, which is harmless). */
export type EndingResult =
  | { kind: "ended" | "offered" | "declined" | "repeat" }
  | { kind: "refused"; reason: "notPlaying" | "notYourGame" | "noOffer" | "tooSoon" | "unreadable" };

export class Match {
  readonly record: MatchRecord;
  readonly moves: PlayedMove[];
  readonly game: Game;

  constructor(record: MatchRecord, moves: PlayedMove[] = []) {
    this.record = record;
    this.moves = moves;
    this.game = new Game();
    // Every stored move was checked once already; replaying on trust plays a legal one the same way.
    for (const played of moves) this.game.playTrusted(decodeMove(played.move, this.game.sideToMove)!);
  }

  static waiting(id: string, code: string, black: Seat, now: number): Match {
    return new Match({ id, code, created: now, started: null, ended: null, black, white: null, status: "waiting", random: false, end: null, disagreed: false, rated: null, ratings: null, reports: {}, lastMove: null });
  }

  colorOf(player: string): Color | null {
    if (this.record.black.id === player) return "black";
    if (this.record.white?.id === player) return "white";
    return null;
  }

  seat(color: Color): Seat | null {
    return color === "black" ? this.record.black : this.record.white;
  }

  /** Whose turn it is, while the game is being played. */
  get toMove(): Color {
    return colorOf(this.game.sideToMove);
  }

  /** The second player sits down, and the game begins. */
  start(white: Seat, black: Seat, now: number): void {
    this.record.white = white;
    this.record.black = black;
    this.record.status = "playing";
    this.record.started = now;
  }

  /** A move from `player`: played, a retry of one already played (ignored, so a retry is
   *  harmless), or refused. In shadow mode a move the rules refuse is played anyway when it moves
   *  the player's own piece, and the game is no longer rated. */
  move(player: string, ply: unknown, value: unknown, shadow: boolean, now: number): MoveResult {
    const color = this.colorOf(player);
    if (!color) return { kind: "refused", reason: "notYourGame" };
    if (typeof ply !== "number" || !Number.isInteger(ply) || ply < 0) return { kind: "refused", reason: "ply" };
    if (ply < this.moves.length) {
      const earlier = this.moves[ply].move;
      return Array.isArray(value) && value[0] === earlier[0] && value[1] === earlier[1] ? { kind: "repeat" } : { kind: "refused", reason: "ply" };
    }
    if (this.record.status !== "playing") {
      // A move after a resignation or an agreed draw only crossed with it on the way here.
      const kind = this.record.end?.kind;
      const disagreement = shadow && kind !== undefined && isOnTheBoard(kind) ? `a move after the end (${kind})` : undefined;
      if (disagreement) this.record.disagreed = true;
      return { kind: "refused", reason: "notPlaying", disagreement };
    }
    if (ply > this.moves.length) return { kind: "refused", reason: "ply" };
    if (color !== this.toMove) return { kind: "refused", reason: "notYourTurn" };
    const move = decodeMove(value, this.game.sideToMove);
    if (move === null) return { kind: "refused", reason: "unreadable" };

    let disagreement: string | undefined;
    if (this.game.isLegal(move)) this.game.play(move);
    else if (!shadow) return { kind: "refused", reason: "illegal" };
    else {
      try {
        this.game.playTrusted(move);
      } catch {
        return { kind: "refused", reason: "illegal" };
      }
      disagreement = `illegal by the server's rules: ${JSON.stringify(value)}`;
      this.record.disagreed = true;
    }
    const played: PlayedMove = { ply, move: encodeMove(move), at: now, trusted: disagreement !== undefined };
    this.moves.push(played);
    this.record.lastMove = now;
    // Moving on is how a player says no to a draw without saying it.
    const offer = this.record.drawOffer ?? null;
    const offerLapsed = offer !== null && offer !== color;
    if (offerLapsed) this.record.drawOffer = null;
    const outcome = this.game.outcome;
    if (outcome) this.finish({ kind: outcome.kind, winner: outcome.winner === null ? null : colorOf(outcome.winner), ply: this.moves.length }, now);
    return { kind: "played", played, ended: outcome !== null, offerLapsed, disagreement };
  }

  /** `player` gives the game up, whoever's turn it is: it ends, won by the other. */
  resign(player: string, now: number): EndingResult {
    const color = this.colorOf(player);
    if (!color) return { kind: "refused", reason: "notYourGame" };
    const winner: Color = color === "white" ? "black" : "white";
    const end = this.record.end;
    if (end?.kind === "resignation" && end.winner === winner) return { kind: "repeat" };
    if (this.record.status !== "playing") return { kind: "refused", reason: "notPlaying" };
    this.finish({ kind: "resignation", winner, ply: this.moves.length }, now);
    return { kind: "ended" };
  }

  /** `player` offers a draw, or accepts or declines the one the other offered. An offer stands
   *  until the other answers it or moves; offering while the other's offer stands accepts it. A
   *  player who has offered waits a move each (`movesBetweenOffers`) before offering again. */
  draw(player: string, action: unknown, now: number): EndingResult {
    const color = this.colorOf(player);
    if (!color) return { kind: "refused", reason: "notYourGame" };
    if (action !== "offer" && action !== "accept" && action !== "decline") return { kind: "refused", reason: "unreadable" };
    // A retry of the offer or acceptance that agreed it.
    if (this.record.end?.kind === "agreement" && action !== "decline") return { kind: "repeat" };
    if (this.record.status !== "playing") return { kind: "refused", reason: "notPlaying" };
    const offer = this.record.drawOffer ?? null;
    const theirs = offer !== null && offer !== color;
    if (action === "decline") {
      if (!theirs) return { kind: "repeat" };
      this.record.drawOffer = null;
      return { kind: "declined" };
    }
    if (theirs) {
      this.finish({ kind: "agreement", winner: null, ply: this.moves.length }, now);
      return { kind: "ended" };
    }
    if (action === "accept") return { kind: "refused", reason: "noOffer" };
    if (offer === color) return { kind: "repeat" };
    const last = this.record.drawOffered?.[color];
    if (last !== undefined && this.moves.length < last + movesBetweenOffers) return { kind: "refused", reason: "tooSoon" };
    this.record.drawOffer = color;
    this.record.drawOffered = { ...this.record.drawOffered, [color]: this.moves.length };
    return { kind: "offered" };
  }

  /** Shadow mode: the end an app saw, as "checkmate white", "stalemate black", "repetition" or
   *  "quietMoveLimit" after `ply` moves. Returns what disagreed, if anything. An app that says the
   *  game ended where the server's rules say it goes on is trusted: the game ends, disputed. */
  report(player: string, ply: unknown, outcome: unknown, now: number): { disagreement?: string; ended: boolean } {
    const color = this.colorOf(player);
    if (!color || typeof outcome !== "string" || outcome.length > 40) return { ended: false };
    // A resignation or an agreed draw is the server's to say, and it tells the apps: one saying
    // so back has seen nothing of its own.
    if (/^(resignation|agreement)\b/.test(outcome)) return { ended: false };
    this.record.reports[color] = `${outcome} @${ply}`;
    if (this.record.status === "playing") {
      this.record.disagreed = true;
      this.finish({ kind: "disputed", winner: null, ply: this.moves.length }, now);
      return { disagreement: `the app saw "${outcome}" after ${ply} moves; the server's game goes on`, ended: true };
    }
    if (this.record.status !== "over" || !this.record.end) return { ended: false };
    const end = this.record.end;
    const ours = end.winner ? `${end.kind} ${end.winner}` : end.kind;
    if (!isOnTheBoard(end.kind) || (ours === outcome && ply === end.ply)) return { ended: false };
    this.record.disagreed = true;
    return { disagreement: `the app saw "${outcome}" after ${ply} moves; the server "${ours}" after ${end.ply}`, ended: false };
  }

  /** Nobody has moved for 90 days: the game ends, unrated. */
  abandon(now: number): void {
    if (this.record.status === "playing") this.finish({ kind: "abandoned", winner: null, ply: this.moves.length }, now);
  }

  /** Whether the result may count for ratings, before the daily limit (C10): both players rated,
   *  an ending on the board, a resignation or an agreed draw, and nothing disputed. */
  get rateable(): boolean {
    const { black, white, end, disagreed } = this.record;
    return black.rating !== null && white?.rating != null && !disagreed && end !== null && end.kind !== "abandoned" && end.kind !== "disputed";
  }

  /** Each side's score, for the ratings: a resignation is a loss, an agreed draw a half each. */
  scores(): { black: number; white: number } | null {
    const end = this.record.end;
    if (!end || end.kind === "abandoned" || end.kind === "disputed") return null;
    if (end.kind === "agreement") return { black: 0.5, white: 0.5 };
    if (end.kind === "resignation") return { black: end.winner === "black" ? 1 : 0, white: end.winner === "white" ? 1 : 0 };
    const outcome = { kind: end.kind, winner: end.winner === null ? null : sideOf(end.winner) };
    return { black: scoreOf(1, outcome), white: scoreOf(0, outcome) };
  }

  private finish(end: End, now: number): void {
    this.record.status = "over";
    this.record.end = end;
    this.record.ended = now;
    this.record.drawOffer = null;
  }

  /** The game as the app sees it: `GET /v1/games/<code>` and the socket's first frame. */
  view() {
    const r = this.record;
    return {
      id: r.id,
      code: r.code,
      status: r.status,
      black: r.black,
      white: r.white,
      moves: this.moves.map((m) => m.move),
      toMove: r.status === "playing" ? this.toMove : null,
      random: r.random ?? false,
      drawOffer: r.drawOffer ?? null,
      end: r.end,
      rated: r.rated,
      ratings: r.ratings,
      created: r.created,
      started: r.started,
      ended: r.ended,
    };
  }
}

export type GameView = ReturnType<Match["view"]>;

/** A game's code: six capital letters, as `OnlineLobby.newCode()` makes them. */
export function newCode(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(6));
  return Array.from(bytes, (b) => String.fromCharCode(65 + (b % 26))).join("");
}

export function readCode(value: string): string | null {
  const code = value.toUpperCase();
  return /^[A-Z]{6}$/.test(code) ? code : null;
}
