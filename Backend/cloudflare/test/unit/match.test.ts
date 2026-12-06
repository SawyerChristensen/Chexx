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

describe("giving a game up, and agreeing a draw", () => {
  const view = (match: Match) => match.view();

  it("a resignation ends the game, won by the other, whoever's turn it is", () => {
    const match = started();
    match.move("wes", 0, wire("e4", "e5"), false, t0 + 2);
    expect(match.toMove).toBe("black");
    expect(match.resign("eve", t0 + 3)).toEqual({ kind: "refused", reason: "notYourGame" });
    expect(match.resign("wes", t0 + 3)).toEqual({ kind: "ended" });
    expect(match.record.end).toEqual({ kind: "resignation", winner: "black", ply: 1 });
    expect(match.record).toMatchObject({ status: "over", ended: t0 + 3 });
    expect(match.rateable).toBe(true);
    expect(match.scores()).toEqual({ black: 1, white: 0 });
    // A retry is harmless; the winner cannot resign a game they have won.
    expect(match.resign("wes", t0 + 4)).toEqual({ kind: "repeat" });
    expect(match.resign("bea", t0 + 4)).toEqual({ kind: "refused", reason: "notPlaying" });
    expect(match.record.ended).toBe(t0 + 3);
  });

  it("a game nobody has joined cannot be resigned, nor a draw offered in it", () => {
    const match = Match.waiting("game-1", "ABCDEF", seat("bea"), t0);
    expect(match.resign("bea", t0 + 1)).toEqual({ kind: "refused", reason: "notPlaying" });
    expect(match.draw("bea", "offer", t0 + 1)).toEqual({ kind: "refused", reason: "notPlaying" });
  });

  it("a draw offered stands until it is accepted, and then counts as a half each", () => {
    const match = started(seat("bea", 1200), seat("wes", 1000));
    expect(view(match).drawOffer).toBeNull();
    expect(match.draw("bea", "accept", t0 + 2)).toEqual({ kind: "refused", reason: "noOffer" });
    expect(match.draw("bea", "maybe", t0 + 2)).toEqual({ kind: "refused", reason: "unreadable" });
    expect(match.draw("eve", "offer", t0 + 2)).toEqual({ kind: "refused", reason: "notYourGame" });
    expect(match.draw("bea", "offer", t0 + 2)).toEqual({ kind: "offered" });
    expect(view(match).drawOffer).toBe("black");
    // Again, and accepting one's own offer, change nothing.
    expect(match.draw("bea", "offer", t0 + 3)).toEqual({ kind: "repeat" });
    expect(match.draw("bea", "accept", t0 + 3)).toEqual({ kind: "refused", reason: "noOffer" });
    expect(match.draw("bea", "decline", t0 + 3)).toEqual({ kind: "repeat" });
    expect(match.draw("wes", "accept", t0 + 4)).toEqual({ kind: "ended" });
    expect(match.record.end).toEqual({ kind: "agreement", winner: null, ply: 0 });
    expect(view(match)).toMatchObject({ status: "over", drawOffer: null });
    expect(match.rateable).toBe(true);
    expect(match.scores()).toEqual({ black: 0.5, white: 0.5 });
    // The retry of what agreed it is harmless.
    expect(match.draw("wes", "accept", t0 + 5)).toEqual({ kind: "repeat" });
    expect(match.draw("bea", "offer", t0 + 5)).toEqual({ kind: "repeat" });
    expect(match.draw("wes", "decline", t0 + 5)).toEqual({ kind: "refused", reason: "notPlaying" });
  });

  it("two offers that cross are an agreement", () => {
    const match = started();
    expect(match.draw("wes", "offer", t0 + 2)).toEqual({ kind: "offered" });
    expect(match.draw("bea", "offer", t0 + 3)).toEqual({ kind: "ended" });
    expect(match.record.end?.kind).toBe("agreement");
  });

  it("declining, or moving on, puts an offer away; the offerer's own move leaves it", () => {
    const match = started();
    match.draw("wes", "offer", t0 + 2);
    // White offered and then moved: the offer still stands.
    expect(match.move("wes", 0, wire("e4", "e5"), false, t0 + 3)).toMatchObject({ kind: "played", offerLapsed: false });
    expect(view(match).drawOffer).toBe("white");
    // Black moves on instead of answering.
    expect(match.move("bea", 1, wire("e7", "e6"), false, t0 + 4)).toMatchObject({ kind: "played", offerLapsed: true });
    expect(view(match).drawOffer).toBeNull();
    expect(match.draw("bea", "accept", t0 + 5)).toEqual({ kind: "refused", reason: "noOffer" });

    expect(match.draw("wes", "offer", t0 + 6)).toEqual({ kind: "offered" });
    expect(match.draw("bea", "decline", t0 + 7)).toEqual({ kind: "declined" });
    expect(view(match).drawOffer).toBeNull();
  });

  it("a player who offered waits a move each before offering again", () => {
    const match = started();
    expect(match.draw("wes", "offer", t0 + 2)).toEqual({ kind: "offered" });
    match.draw("bea", "decline", t0 + 3);
    expect(match.draw("wes", "offer", t0 + 4)).toEqual({ kind: "refused", reason: "tooSoon" });
    match.move("wes", 0, wire("e4", "e5"), false, t0 + 5);
    expect(match.draw("wes", "offer", t0 + 6)).toEqual({ kind: "refused", reason: "tooSoon" });
    // The other player has made no offer yet.
    expect(match.draw("bea", "offer", t0 + 6)).toEqual({ kind: "offered" });
    match.move("bea", 1, wire("e7", "e6"), false, t0 + 7);
    match.draw("wes", "decline", t0 + 8);
    expect(match.draw("wes", "offer", t0 + 9)).toEqual({ kind: "offered" });
  });

  it("comes back from storage with its offer, and a game stored before offers has none", () => {
    const match = started();
    match.draw("wes", "offer", t0 + 2);
    const again = new Match(structuredClone(match.record), structuredClone(match.moves));
    expect(again.view().drawOffer).toBe("white");
    expect(again.draw("bea", "accept", t0 + 3)).toEqual({ kind: "ended" });

    const older = started();
    delete older.record.drawOffer;
    delete older.record.drawOffered;
    expect(older.view().drawOffer).toBeNull();
    expect(older.draw("bea", "offer", t0 + 2)).toEqual({ kind: "offered" });
  });

  it("in shadow mode, a move that crossed with the end, or an app saying it back, disputes nothing", () => {
    const match = started();
    match.move("wes", 0, wire("e4", "e5"), true, t0 + 2);
    match.resign("wes", t0 + 3);
    const late = match.move("bea", 1, wire("e7", "e6"), true, t0 + 4);
    expect(late).toEqual({ kind: "refused", reason: "notPlaying", disagreement: undefined });
    expect(match.report("bea", 1, "resignation black", t0 + 5)).toEqual({ ended: false });
    expect(match.report("bea", 2, "checkmate white", t0 + 5)).toEqual({ ended: false });
    expect(match.record.disagreed).toBe(false);
    expect(match.rateable).toBe(true);

    // Nor does an app that says a game still going was resigned end it.
    const going = started();
    expect(going.report("wes", 0, "resignation white", t0 + 2)).toEqual({ ended: false });
    expect(going.report("wes", 0, "agreement", t0 + 2)).toEqual({ ended: false });
    expect(going.record.status).toBe("playing");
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
