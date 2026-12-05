// The referee (src/games/match.ts): who may move when, what a retry does, how a game ends and
// whether it counts for ratings, and shadow mode (CLOUDFLARE_PLAN.md §5). Pure: time is passed in.

import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { Match, newCode, readCode, type Seat } from "../../src/games/match";
import { Game } from "../../src/rules/game";
import { decodeHexPgn, encodeMove } from "../../src/rules/hexpgn";
import { glinski } from "../../src/rules/variant";

const cell = (name: string) => glinski.board.cellNamed(name);
const wire = (from: string, to: string): [number, number] => [cell(from), cell(to)];
const seat = (id: string, rating: number | null = 1000): Seat => ({ id, name: id, country: "", avatar: null, rating });
const t0 = 1_800_000_000_000;

function started(black: Seat = seat("bea"), white: Seat = seat("wes")): Match {
  const match = Match.waiting("game-1", "ABCDEF", black, t0);
  match.start(white, black, t0 + 1);
  return match;
}

/** The shortest 1.x game that ended in checkmate and replays by the rules, as wire moves. */
function shortestMate(): { moves: [number, number][]; winner: "white" | "black" } {
  const games = JSON.parse(readFileSync(new URL("../../../../Tests/Support/Fixtures/v1-games.json", import.meta.url), "utf8")) as { hexPgn: number[]; status: string; sideToMove: string }[];
  const mates = games.filter((g) => g.status === "checkmate").sort((a, b) => a.hexPgn.length - b.hexPgn.length);
  for (const g of mates) {
    try {
      const moves = decodeHexPgn(g.hexPgn);
      Game.replaying(moves);
      return { moves: moves.map(encodeMove), winner: g.sideToMove === "white" ? "black" : "white" };
    } catch {
      // Needs 1.x's late en passant: try the next.
    }
  }
  throw new Error("no checkmate replays");
}

describe("a game", () => {
  it("seats the maker as Black and the one who joins as White, who moves first", () => {
    const match = Match.waiting("game-1", "ABCDEF", seat("bea"), t0);
    expect(match.view()).toMatchObject({ status: "waiting", toMove: null, white: null });
    expect(match.move("bea", 0, wire("e4", "e5"), false, t0).kind).toBe("refused");
    match.start(seat("wes"), seat("bea"), t0 + 1);
    expect(match.view()).toMatchObject({ status: "playing", toMove: "white" });
    expect(match.colorOf("wes")).toBe("white");
    expect(match.colorOf("bea")).toBe("black");
  });

  it("takes a move only from the player whose turn it is, at the next ply", () => {
    const match = started();
    const refusal = (player: string, ply: unknown, move: unknown) => {
      const result = match.move(player, ply, move, false, t0 + 2);
      return result.kind === "refused" ? result.reason : result.kind;
    };
    expect(refusal("eve", 0, wire("e4", "e5"))).toBe("notYourGame");
    expect(refusal("bea", 0, wire("e7", "e6"))).toBe("notYourTurn");
    expect(refusal("wes", 1, wire("e4", "e5"))).toBe("ply");
    expect(refusal("wes", -1, wire("e4", "e5"))).toBe("ply");
    expect(refusal("wes", "0", wire("e4", "e5"))).toBe("ply");
    expect(refusal("wes", 0, [cell("e4")])).toBe("unreadable");
    expect(refusal("wes", 0, "e4e5")).toBe("unreadable");
    expect(refusal("wes", 0, wire("e4", "e5"))).toBe("played");
    expect(match.toMove).toBe("black");
    expect(refusal("bea", 1, wire("e7", "e6"))).toBe("played");
    expect(match.view().moves).toEqual([wire("e4", "e5"), wire("e7", "e6")]);
  });

  it("plays a move sent twice once, and refuses another move at a ply already played", () => {
    const match = started();
    match.move("wes", 0, wire("e4", "e5"), false, t0 + 2);
    expect(match.move("wes", 0, wire("e4", "e5"), false, t0 + 3).kind).toBe("repeat");
    expect(match.move("wes", 0, wire("f5", "f6"), false, t0 + 3)).toEqual({ kind: "refused", reason: "ply" });
    expect(match.moves.length).toBe(1);
  });

  it("refuses an illegal move", () => {
    const match = started();
    expect(match.move("wes", 0, wire("e4", "e7"), false, t0 + 2)).toEqual({ kind: "refused", reason: "illegal" });
    expect(match.move("wes", 0, wire("e7", "e6"), false, t0 + 2)).toEqual({ kind: "refused", reason: "illegal" });
    expect(match.record.disagreed).toBe(false);
  });

  it("ends at checkmate, with the winner, and counts when both players are rated", () => {
    const { moves, winner } = shortestMate();
    const match = started();
    let last;
    for (const [ply, move] of moves.entries()) {
      const player = ply % 2 === 0 ? "wes" : "bea";
      last = match.move(player, ply, move, false, t0 + 10 + ply);
      expect(last.kind, `move ${ply}`).toBe("played");
    }
    expect(last).toMatchObject({ kind: "played", ended: true });
    expect(match.record.end).toEqual({ kind: "checkmate", winner, ply: moves.length });
    expect(match.record.status).toBe("over");
    expect(match.rateable).toBe(true);
    expect(match.scores()).toEqual(winner === "black" ? { black: 1, white: 0 } : { black: 0, white: 1 });
    expect(match.move("wes", moves.length, wire("e4", "e5"), false, t0 + 99)).toEqual({ kind: "refused", reason: "notPlaying" });
  });

  it("against a guest never counts, for either player (decision C10)", () => {
    expect(started(seat("bea"), seat("guest", null)).rateable).toBe(false);
    expect(started(seat("guest", null), seat("wes")).rateable).toBe(false);
  });

  it("comes back the same from the moves stored", () => {
    const match = started();
    match.move("wes", 0, wire("e4", "e5"), false, t0 + 2);
    match.move("bea", 1, wire("e7", "e6"), false, t0 + 3);
    const again = new Match(structuredClone(match.record), structuredClone(match.moves));
    expect(again.view()).toEqual(match.view());
    expect(again.move("wes", 2, wire("f5", "f6"), false, t0 + 4).kind).toBe("played");
  });

  it("nobody has moved in for 90 days ends unrated", () => {
    const match = started();
    match.move("wes", 0, wire("e4", "e5"), false, t0 + 2);
    match.abandon(t0 + 3);
    expect(match.record.end).toEqual({ kind: "abandoned", winner: null, ply: 1 });
    expect(match.rateable).toBe(false);
    expect(match.scores()).toBeNull();
  });
});

describe("shadow mode", () => {
  it("plays an illegal move of the player's own piece, records why, and the game no longer counts", () => {
    const match = started();
    const result = match.move("wes", 0, wire("e4", "e7"), true, t0 + 2);
    expect(result).toMatchObject({ kind: "played", played: { ply: 0, move: wire("e4", "e7"), trusted: true } });
    expect(result.kind === "played" && result.disagreement).toContain("illegal by the server's rules");
    expect(match.record.disagreed).toBe(true);
    expect(match.rateable).toBe(false);
  });

  it("still refuses moving the opponent's piece, or an empty tile", () => {
    const match = started();
    expect(match.move("wes", 0, wire("e7", "e6"), true, t0 + 2)).toMatchObject({ kind: "refused", reason: "illegal" });
    expect(match.move("wes", 0, wire("f6", "f7"), true, t0 + 2)).toMatchObject({ kind: "refused", reason: "illegal" });
    expect(match.record.disagreed).toBe(false);
  });

  it("an app that saw the same end changes nothing; one that saw another marks the game", () => {
    const { moves, winner } = shortestMate();
    const match = started();
    for (const [ply, move] of moves.entries()) match.move(ply % 2 === 0 ? "wes" : "bea", ply, move, true, t0 + 10 + ply);
    expect(match.report("wes", moves.length, `checkmate ${winner}`, t0 + 99)).toEqual({ ended: false });
    expect(match.rateable).toBe(true);
    const other = match.report("bea", moves.length, "stalemate black", t0 + 99);
    expect(other.disagreement).toContain("stalemate black");
    expect(match.record.disagreed).toBe(true);
    expect(match.rateable).toBe(false);
  });

  it("an app that saw an end the server didn't ends the game, disputed and unrated", () => {
    const match = started();
    match.move("wes", 0, wire("e4", "e5"), true, t0 + 2);
    const report = match.report("bea", 1, "checkmate white", t0 + 3);
    expect(report.ended).toBe(true);
    expect(match.record.end).toEqual({ kind: "disputed", winner: null, ply: 1 });
    expect(match.rateable).toBe(false);
  });

  it("a move after the board's end is a disagreement too", () => {
    const { moves } = shortestMate();
    const match = started();
    for (const [ply, move] of moves.entries()) match.move(ply % 2 === 0 ? "wes" : "bea", ply, move, true, t0 + 10 + ply);
    const late = match.move(moves.length % 2 === 0 ? "wes" : "bea", moves.length, wire("e4", "e5"), true, t0 + 99);
    expect(late).toMatchObject({ kind: "refused", reason: "notPlaying" });
    expect(late.kind === "refused" && late.disagreement).toContain("a move after the end");
    expect(match.rateable).toBe(false);
  });
});

describe("a game's code", () => {
  it("is six capital letters, as `OnlineLobby.newCode()` makes them, read in either case", () => {
    for (let i = 0; i < 100; i++) expect(newCode()).toMatch(/^[A-Z]{6}$/);
    expect(readCode("abcdef")).toBe("ABCDEF");
    expect(readCode("ABCDE")).toBeNull();
    expect(readCode("ABCDE1")).toBeNull();
  });
});
