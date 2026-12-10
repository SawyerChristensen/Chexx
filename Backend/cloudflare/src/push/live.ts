// The Lock Screen's Live Activity of an online game, kept up to date from here. The app updates it
// itself while it runs, but a phone that is locked has put the app to sleep: without these, the
// activity went on saying "Waiting on Sam…" after Sam had moved. So the app sends each activity's
// push token (`PUT /v1/games/<code>/live-activity`), the game's object keeps it, and after every move,
// resignation or draw agreed the other player's activity is sent the game as it now stands, and at
// the end how it ended. The token is forgotten once the game is over.
//
// The state is the app's `LiveGame` (HexChessKit/UI/LiveActivity/LiveGame.swift), as the app's own
// JSONEncoder writes it: ActivityKit reads it with a plain JSONDecoder, and no app code runs first.
// `Tests/Support/Wire/live-activity-pushes.json` holds an update and an end, which `WireTests`
// decodes as `LiveGame` and checks against the app's own for the same game. Without an APNs key
// (a local run) what would have been sent is kept for `GET /v1/dev/pushes`, kind `liveactivity`.

import type { Color, EndKind, Match } from "../games/match";
import { fromOf, toOf } from "../rules/board";
import { apnsConfig, sendPush, type PushResult } from "./apns";
import { keep, type PushEnv } from "./push";

/** `LiveGame`, a key for each of its stored properties. The optional ones are left out when nil, as
 *  the app's encoder leaves them. */
export interface LiveGame {
  variant: string;
  opponentName: string;
  playsWhite: boolean;
  whiteToMove: boolean;
  board: string;
  lastMove: number[];
  captured?: string;
  check?: number;
  result?: "won" | "lost" | "drawn";
  ending?: string;
  /** Seconds since 1 January 2001: how Foundation's JSONDecoder reads a `Date` by default. */
  lastUpdated: number;
}

/** Where a player's Live Activity of one game is: its push token, and the name it shows the
 *  opponent by, which the app chose (a player without a name is "Unknown Player" in the phone's own
 *  language). */
export interface LiveFollower {
  token: string;
  sandbox: boolean;
  opponentName: string;
}

/** Seconds from 1970 to 2001. */
const referenceDate = 978_307_200;

/** How long a finished game's result stays on the Lock Screen, as `LiveActivityStore.resultLasts`. */
export const resultLasts = 15 * 60;

/** How long APNs keeps trying a phone that is off: a Live Activity lasts eight hours at most. */
const lasts = 8 * 60 * 60;

/** How each end is named, as `Outcome.methodName` names it. An abandoned or disputed game is none
 *  of the app's: its activity is left as it was, and the app ends it at its next launch. */
const endingNames: Partial<Record<EndKind, string>> = {
  checkmate: "Checkmate",
  stalemate: "Stalemate",
  quietMoveLimit: "Fifty-Move Rule",
  repetition: "Threefold Repetition",
  resignation: "Resignation",
  agreement: "Agreement",
};

/** `PUT /v1/games/<code>/live-activity`'s body, `{token, sandbox, opponentName}`; null if it is not
 *  one. The token is hex, and may be longer than a device's. */
export function readFollower(body: Record<string, unknown>): LiveFollower | null {
  const { token, sandbox, opponentName } = body;
  if (typeof token !== "string" || !/^[0-9a-f]{64,400}$/.test(token)) return null;
  if (typeof opponentName !== "string" || opponentName.length > 200) return null;
  return { token, sandbox: sandbox === true, opponentName };
}

/** `match` as `color`'s Lock Screen shows it, `LiveGame(_:playedAs:against:at:)`. Null for a game
 *  that ended in a way the app has no words for. */
export function liveGame(match: Match, color: Color, opponentName: string, now: number): LiveGame | null {
  const game = match.game;
  const board = game.board;
  const state: LiveGame = {
    variant: game.variant.id,
    opponentName,
    playsWhite: color === "white",
    whiteToMove: board.side === 0,
    board: game.letters(),
    lastMove: [],
    lastUpdated: now / 1000 - referenceDate,
  };
  const last = game.records.at(-1);
  if (last) {
    state.lastMove = [fromOf(last.move), toOf(last.move)];
    if (last.captured !== 0) state.captured = game.pieceLetter(last.captured);
  }
  if (board.isInCheck()) state.check = board.royalCell(board.side);
  const end = match.record.end;
  if (end) {
    const ending = endingNames[end.kind];
    const score = match.scores()?.[color];
    if (ending === undefined || score === undefined) return null;
    state.result = score > 0.5 ? "won" : score < 0.5 ? "lost" : "drawn";
    state.ending = ending;
  }
  return state;
}

/** What APNs is sent: an update while the game goes on, and at its end the result, which stays on
 *  the Lock Screen for a while. */
export function livePayload(state: LiveGame, now: number) {
  const timestamp = Math.floor(now / 1000);
  return state.result
    ? { aps: { timestamp, event: "end", "content-state": state, "dismissal-date": timestamp + resultLasts } }
    : { aps: { timestamp, event: "update", "content-state": state } };
}

/** Sends `state` to `player`'s Live Activity. "gone": the activity is over, or the token is no good;
 *  stop sending to it. */
export async function tellLiveActivity(env: PushEnv, player: string, follower: LiveFollower, state: LiveGame, now = Date.now(), fetcher: typeof fetch = fetch): Promise<PushResult | "kept"> {
  const payload = livePayload(state, now);
  const config = apnsConfig(env);
  if (!config) {
    await keep(env.DB, player, "liveactivity", follower.token, payload, now);
    return "kept";
  }
  return sendPush(config, { token: follower.token, sandbox: follower.sandbox }, { type: "liveactivity", payload, lasts, priority: 10 }, now, fetcher);
}
