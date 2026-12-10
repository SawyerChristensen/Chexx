// One online game (CLOUDFLARE_PLAN.md §2.2): named by its code, holding both seats, the moves, the
// end, and both players' open sockets. Moves for one game are applied one at a time and checked
// against the rules (games/match.ts decides; this keeps and tells).
//
// - SQLite storage: one `game` row and a `moves` table, one row a move.
// - Sockets use the hibernation API, tagged with the player's id, so the object can tell whether the
//   opponent is connected; keep-alive pings are answered without waking it.
// - A player may give the game up, or offer a draw the other accepts, declines, or moves on from:
//   by HTTP or down the socket, as a move is.
// - A player with no socket open to the game is sent a notification of each move, resignation,
//   draw offered and draw accepted that the other makes (push/push.ts).
// - A player whose phone shows the game on its Lock Screen is sent the board after each move the
//   other makes, socket or not, and at the end the result (push/live.ts): one `live` row a player.
// - One alarm, written only when it moves: a game nobody joins goes after 7 days, a finished game
//   7 days after its end, and one nobody has moved in for 90 days ends unrated.
// - At the end it writes the result and both ratings to D1 (games/results.ts), and again from the
//   alarm if that failed: keyed by the game's id, a retry never counts twice.

import { DurableObject } from "cloudflare:workers";
import type { Env } from "../env";
import { Match, type Color, type EndingResult, type MatchRecord, type PlayedMove, type Seat } from "../games/match";
import { recordDisagreement, recordResult, voidResult } from "../games/results";
import { liveGame, tellLiveActivity, type LiveFollower } from "../push/live";
import { tell, type GameNews } from "../push/push";
import { alarmChange } from "./alarm";

const day = 24 * 60 * 60 * 1000;
export const waitingLife = 7 * day;
export const overLife = 7 * day;
export const idleLife = 90 * day;

export type JoinAnswer = { game: ReturnType<Match["view"]> } | { error: "notFound" | "full" | "signIn" };
export interface Refusal {
  ply: number | null;
  reason: string;
}
export type MoveAnswer = { game: ReturnType<Match["view"]> } | { refused: Refusal } | { error: "notFound" };

export class GameObject extends DurableObject<Env> {
  private match: Match | null = null;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair(JSON.stringify({ t: "ping" }), JSON.stringify({ t: "pong" })));
    ctx.blockConcurrencyWhile(async () => this.load());
  }

  /** Reads the game back, if there is one. An object asked about a code nobody uses writes nothing,
   *  so it leaves nothing behind. */
  private load(): void {
    const sql = this.ctx.storage.sql;
    if (!sql.exec("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'game'").toArray().length) return;
    const row = sql.exec<{ record: string }>("SELECT record FROM game WHERE k = 1").toArray()[0];
    if (!row) return;
    const moves = sql
      .exec<{ ply: number; from_cell: number; to_value: number; at: number; trusted: number }>("SELECT * FROM moves ORDER BY ply")
      .toArray()
      .map((m): PlayedMove => ({ ply: m.ply, move: [m.from_cell, m.to_value], at: m.at, trusted: m.trusted === 1 }));
    this.match = new Match(JSON.parse(row.record) as MatchRecord, moves);
  }

  private save(): void {
    const sql = this.ctx.storage.sql;
    sql.exec("CREATE TABLE IF NOT EXISTS game (k INTEGER PRIMARY KEY CHECK (k = 1), record TEXT NOT NULL)");
    sql.exec("CREATE TABLE IF NOT EXISTS moves (ply INTEGER PRIMARY KEY, from_cell INTEGER NOT NULL, to_value INTEGER NOT NULL, at INTEGER NOT NULL, trusted INTEGER NOT NULL)");
    sql.exec("INSERT OR REPLACE INTO game (k, record) VALUES (1, ?)", JSON.stringify(this.match!.record));
    sql.exec("CREATE TABLE IF NOT EXISTS live (player TEXT PRIMARY KEY, token TEXT NOT NULL, sandbox INTEGER NOT NULL, opponent TEXT NOT NULL)");
  }

  private get shadow(): boolean {
    return this.env.SHADOW_MODE === "true";
  }

  // MARK: Requests from the Worker

  /** Opens a game here under `code`, with `black` seated, and `white` too for Random Match. Null if
   *  the code is taken: the Worker draws another. */
  async create(id: string, code: string, black: string, white: string | null): Promise<ReturnType<Match["view"]> | null> {
    if (this.match) return null;
    const now = Date.now();
    const blackSeat = await seatOf(this.env.DB, black);
    const whiteSeat = white ? await seatOf(this.env.DB, white) : null;
    if (this.match || !blackSeat || (white && !whiteSeat)) return null;
    const match = Match.waiting(id, code, blackSeat, now);
    if (whiteSeat) {
      match.start(whiteSeat, blackSeat, now);
      match.record.random = true;
    }
    this.match = match;
    this.save();
    await this.moveAlarm(now);
    return match.view();
  }

  view(): ReturnType<Match["view"]> | null {
    return this.match?.view() ?? null;
  }

  /** Takes the White seat; for a player already seated it is a resume. */
  async join(player: string): Promise<JoinAnswer> {
    const match = this.match;
    if (!match) return { error: "notFound" };
    if (match.colorOf(player)) return { game: match.view() };
    if (match.record.status !== "waiting") return { error: "full" };
    const now = Date.now();
    // The ratings in the seats are those as the game starts: both read now.
    const [white, black] = await Promise.all([seatOf(this.env.DB, player), seatOf(this.env.DB, match.record.black.id)]);
    if (!white) return { error: "signIn" };
    if (match.record.status !== "waiting") return match.colorOf(player) ? { game: match.view() } : { error: "full" };
    match.start(white, black ?? match.record.black, now);
    this.save();
    this.broadcast({ t: "joined", seat: white, black: match.record.black });
    await this.moveAlarm(now);
    return { game: match.view() };
  }

  /** A move by HTTP, for when the socket is closed. */
  async move(player: string, ply: unknown, move: unknown): Promise<MoveAnswer> {
    if (!this.match) return { error: "notFound" };
    const refused = await this.play(player, ply, move);
    return refused ? { refused } : { game: this.match.view() };
  }

  /** `player` gives the game up: it ends, won by the other. */
  async resign(player: string): Promise<MoveAnswer> {
    if (!this.match) return { error: "notFound" };
    const refused = await this.settle(player, this.match.resign(player, Date.now()));
    return refused ? { refused } : { game: this.match.view() };
  }

  /** `player` offers a draw (`offer`), or answers the other's (`accept`, `decline`). */
  async draw(player: string, action: unknown): Promise<MoveAnswer> {
    if (!this.match) return { error: "notFound" };
    const refused = await this.settle(player, this.match.draw(player, action, Date.now()));
    return refused ? { refused } : { game: this.match.view() };
  }

  /** Shadow mode: the end an app saw. */
  async report(player: string, ply: unknown, outcome: unknown): Promise<{ ok: boolean } | { error: "notFound" }> {
    const match = this.match;
    if (!match) return { error: "notFound" };
    if (!this.shadow) return { ok: true };
    const now = Date.now();
    const wasOver = match.record.status === "over";
    const { disagreement, ended } = match.report(player, ply, outcome, now);
    this.save();
    if (disagreement) {
      this.ctx.waitUntil(recordDisagreement(this.env.DB, match, "endReport", disagreement, now));
      if (wasOver && match.record.rated) {
        await voidResult(this.env.DB, match.record.id);
        match.record.rated = false;
        match.record.ratings = null;
        this.save();
        this.broadcast({ t: "over", outcome: match.record.end, rated: false, ratings: null });
      }
    }
    if (ended) await this.finish(now);
    return { ok: true };
  }

  /** `player`'s Live Activity of this game, sent the board after the other's moves. A game already
   *  over has nothing more to show, and keeps nothing. */
  follow(player: string, follower: LiveFollower): "followed" | "notFound" | "notYours" {
    if (!this.match) return "notFound";
    if (!this.match.colorOf(player)) return "notYours";
    if (this.match.record.status === "over") return "followed";
    this.save();
    this.ctx.storage.sql.exec("INSERT OR REPLACE INTO live (player, token, sandbox, opponent) VALUES (?, ?, ?, ?)", player, follower.token, follower.sandbox ? 1 : 0, follower.opponentName);
    return "followed";
  }

  /** Leaves a game nobody joined (`OnlineMatch.leave`): it goes, so no one can join it later. */
  async leave(player: string): Promise<"left" | "notFound" | "started" | "notYours"> {
    const match = this.match;
    if (!match) return "notFound";
    if (match.record.black.id !== player) return "notYours";
    if (match.record.status !== "waiting") return "started";
    await this.forget();
    return "left";
  }

  /** For `/v1/health`: answers without keeping anything. */
  ping(): boolean {
    return true;
  }

  // MARK: Sockets

  async fetch(request: Request): Promise<Response> {
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return new Response("expected a socket", { status: 426 });
    const player = request.headers.get("X-Player-Id") ?? "";
    const match = this.match;
    if (!match) return new Response("no such game", { status: 404 });
    if (!match.colorOf(player)) return new Response("not your game", { status: 403 });
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server, [player]);
    server.send(JSON.stringify({ t: "game", game: match.view() }));
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws: WebSocket, data: string | ArrayBuffer): Promise<void> {
    if (typeof data !== "string" || data.length > 1024) return;
    let frame: Record<string, unknown>;
    try {
      frame = JSON.parse(data) as Record<string, unknown>;
    } catch {
      return;
    }
    const [player] = this.ctx.getTags(ws);
    if (!player) return;
    const match = this.match;
    if (frame.t === "move") {
      const refused = await this.play(player, frame.ply, frame.move);
      if (refused) send(ws, { t: "refused", ...refused });
    } else if (frame.t === "end") {
      await this.report(player, frame.ply, frame.outcome);
    } else if (match && (frame.t === "resign" || frame.t === "draw")) {
      const now = Date.now();
      const refused = await this.settle(player, frame.t === "resign" ? match.resign(player, now) : match.draw(player, frame.action, now));
      if (refused) send(ws, { t: "refused", ...refused });
    }
  }

  async webSocketClose(ws: WebSocket, code: number): Promise<void> {
    try {
      ws.close(code === 1005 ? 1000 : code, "closed");
    } catch {
      // Already closed.
    }
  }

  // MARK: Playing

  /** Plays a move and tells everyone; or says why it was refused. */
  private async play(player: string, ply: unknown, value: unknown): Promise<Refusal | null> {
    const match = this.match!;
    const now = Date.now();
    const result = match.move(player, ply, value, this.shadow, now);
    if (result.kind === "repeat") return null;
    if (result.kind === "refused") {
      if (result.disagreement) {
        this.ctx.waitUntil(recordDisagreement(this.env.DB, match, "illegalMove", result.disagreement, now));
        if (match.record.rated) await this.voidRatings();
      }
      return { ply: typeof ply === "number" ? ply : null, reason: result.reason };
    }
    const { played } = result;
    this.ctx.storage.sql.exec("INSERT INTO moves (ply, from_cell, to_value, at, trusted) VALUES (?, ?, ?, ?, ?)", played.ply, played.move[0], played.move[1], played.at, played.trusted ? 1 : 0);
    this.save();
    if (result.disagreement) this.ctx.waitUntil(recordDisagreement(this.env.DB, match, "illegalMove", result.disagreement, now));
    this.broadcast({ t: "move", ply: played.ply, move: played.move });
    if (result.ended) await this.finish(now);
    else if (result.offerLapsed) this.broadcast({ t: "draw", by: null });
    this.notifyOpponent(player, result.ended ? "over" : "turn");
    this.updateLiveActivity(player);
    return null;
  }

  /** Keeps and tells what a resignation or a draw's offer or answer came to; or says why it was
   *  refused. An end tells for itself (`over`), so only an offer made or declined is a `draw`. A
   *  retry tells nobody again. */
  private async settle(player: string, result: EndingResult): Promise<Refusal | null> {
    if (result.kind === "refused") return { ply: null, reason: result.reason };
    if (result.kind === "repeat") return null;
    const record = this.match!.record;
    this.save();
    if (result.kind === "ended") await this.finish(Date.now());
    else this.broadcast({ t: "draw", by: record.drawOffer ?? null });
    if (result.kind === "offered") this.notifyOpponent(player, "drawOffered");
    else if (result.kind === "ended") this.notifyOpponent(player, record.end?.kind === "resignation" ? "resigned" : "drawAccepted");
    if (result.kind === "ended") this.updateLiveActivity(player);
    return null;
  }

  /** The other player hears `news` of what `actor` did, if no socket of theirs is open to the game. */
  private notifyOpponent(actor: string, news: GameNews): void {
    const match = this.match!;
    const color = match.colorOf(actor);
    if (!color) return;
    const opponent = match.seat(other(color));
    if (!opponent || opponent.id === actor) return;
    if (this.ctx.getWebSockets(opponent.id).some((ws) => ws.readyState === WebSocket.OPEN)) return;
    const name = match.seat(color)?.name ?? "";
    this.ctx.waitUntil(tell(this.env, opponent.id, news, name, match.record.code).catch((e) => console.error(`push failed: ${e}`)));
  }

  /** The other player's Live Activity is shown what `actor` did: their phone may be locked, the app
   *  asleep. `actor`'s own app showed it as it happened. Once the game is over, no activity is kept. */
  private updateLiveActivity(actor: string): void {
    const match = this.match!;
    const color = match.colorOf(actor);
    const opponent = color ? match.seat(other(color)) : null;
    if (!color || !opponent || opponent.id === actor) return;
    const sql = this.ctx.storage.sql;
    const row = sql.exec<{ token: string; sandbox: number; opponent: string }>("SELECT token, sandbox, opponent FROM live WHERE player = ?", opponent.id).toArray()[0];
    if (match.record.status === "over") sql.exec("DELETE FROM live");
    const state = row ? liveGame(match, other(color), row.opponent, Date.now()) : null;
    if (!row || !state) return;
    const follower: LiveFollower = { token: row.token, sandbox: row.sandbox === 1, opponentName: row.opponent };
    const sent = tellLiveActivity(this.env, opponent.id, follower, state).then((result) => {
      if (result === "gone") sql.exec("DELETE FROM live WHERE player = ? AND token = ?", opponent.id, row.token);
    });
    this.ctx.waitUntil(sent.catch((e) => console.error(`live activity push failed: ${e}`)));
  }

  /** The game is over: the result and ratings go to D1, and both players hear. */
  private async finish(now: number): Promise<void> {
    const match = this.match!;
    try {
      const { rated, ratings } = await recordResult(this.env.DB, match);
      match.record.rated = rated;
      match.record.ratings = ratings;
      this.save();
    } catch (e) {
      // The alarm tries again.
      console.error(`couldn't record game ${match.record.id}: ${e}`);
    }
    this.broadcast({ t: "over", outcome: match.record.end, rated: match.record.rated ?? false, ratings: match.record.ratings });
    await this.moveAlarm(now);
  }

  private async voidRatings(): Promise<void> {
    const match = this.match!;
    await voidResult(this.env.DB, match.record.id);
    match.record.rated = false;
    match.record.ratings = null;
    this.save();
    this.broadcast({ t: "over", outcome: match.record.end, rated: false, ratings: null });
  }

  // MARK: The alarm

  async alarm(): Promise<void> {
    const match = this.match;
    if (!match) return this.forget();
    const now = Date.now();
    const r = match.record;
    if (r.status === "waiting" && now >= r.created + waitingLife) return this.forget();
    if (r.status === "playing" && now >= (r.lastMove ?? r.started ?? r.created) + idleLife) {
      match.abandon(now);
      this.save();
      return this.finish(now);
    }
    if (r.status === "over") {
      if (r.rated === null) return this.finish(now);
      if (now >= (r.ended ?? now) + overLife) return this.forget();
    }
    await this.moveAlarm(now);
  }

  /** When the object next needs waking. While a game is played, the alarm stays where it was set
   *  at the start and moves on only when it fires, so a move writes no alarm. */
  private async moveAlarm(now: number): Promise<void> {
    const r = this.match?.record;
    let want: number | null = null;
    if (r?.status === "waiting") want = r.created + waitingLife;
    else if (r?.status === "playing") want = (r.lastMove ?? r.started ?? now) + idleLife;
    else if (r?.status === "over") want = r.rated === null ? now + 60_000 : (r.ended ?? now) + overLife;
    const current = await this.ctx.storage.getAlarm();
    if (r?.status === "playing" && current !== null && current > now) return;
    const change = alarmChange(current, want, now);
    if (change.kind === "set") await this.ctx.storage.setAlarm(change.at);
    else if (change.kind === "delete") await this.ctx.storage.deleteAlarm();
  }

  /** The game goes, and its code is free again. */
  private async forget(): Promise<void> {
    for (const ws of this.ctx.getWebSockets()) {
      try {
        ws.close(4004, "gone");
      } catch {
        // Already closed.
      }
    }
    this.match = null;
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
    this.load();
  }

  private broadcast(frame: unknown): void {
    for (const ws of this.ctx.getWebSockets()) send(ws, frame);
  }
}

/** A player as they sit down: their name, flag, photo and rating now. */
export async function seatOf(db: D1Database, id: string): Promise<Seat | null> {
  const row = await db.prepare("SELECT id, name, country, avatar, elo FROM players WHERE id = ?").bind(id).first<{ id: string; name: string; country: string; avatar: string | null; elo: number | null }>();
  return row ? { id: row.id, name: row.name, country: row.country, avatar: row.avatar, rating: row.elo } : null;
}

const other = (color: Color): Color => (color === "white" ? "black" : "white");

function send(ws: WebSocket, frame: unknown): void {
  try {
    ws.send(JSON.stringify(frame));
  } catch {
    // Closing: the app reconnects and gets the whole game.
  }
}
