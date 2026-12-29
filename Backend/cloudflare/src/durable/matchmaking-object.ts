// Random Match (CLOUDFLARE_PLAN.md §2.2): one object for the whole app (`idFromName("queue")`). The
// app opens a socket to it; the open sockets are the queue. It pairs the two who have waited longest,
// as 1.x's `matchPlayers` meant to, with the first to come playing Black; makes the game in a
// `GameObject`; sends both `{t: "matched", code}` and closes. Closing the socket leaves the queue.
// Rating-band matching can come later, inside this one object.
//
// Whoever has to wait is told what to expect, `{t: "waiting", players, wait}` (`games/outlook.ts`).
// For that alone it keeps something in storage: how the last searches went.

import { DurableObject } from "cloudflare:workers";
import { playersToday } from "../accounts/today";
import type { Env } from "../env";
import { newCode } from "../games/match";
import { remember, usualWait, type Outlook, type Search } from "../games/outlook";

interface Waiting {
  player: string;
  since: number;
  /** Taken by a pairing under way. */
  matching?: boolean;
  /** The player waits on a newer socket instead. */
  replaced?: boolean;
}

/** How long a count of today's players is good for. */
const countLasts = 60 * 1000;

export class MatchmakingObject extends DurableObject<Env> {
  private pairing = false;
  private again = false;
  private counted: { players: number | null; at: number } | null = null;

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair(JSON.stringify({ t: "ping" }), JSON.stringify({ t: "pong" })));
  }

  async fetch(request: Request): Promise<Response> {
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return new Response("expected a socket", { status: 426 });
    const player = request.headers.get("X-Player-Id") ?? "";
    if (!player) return new Response("who?", { status: 400 });
    // A player waits once: a second socket (another device, a reconnect) replaces the first.
    for (const old of this.ctx.getWebSockets(player)) {
      old.serializeAttachment({ ...attachment(old), replaced: true } satisfies Waiting);
      close(old, 4000, "replaced");
    }
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server, [player]);
    server.serializeAttachment({ player, since: Date.now() } satisfies Waiting);
    // Side by side: the pairing never waits for the count.
    this.ctx.waitUntil(this.pair());
    this.ctx.waitUntil(this.tellWhatToExpect(server));
    return new Response(null, { status: 101, webSocket: client });
  }

  /** How many are waiting: for the tests and the health of the queue. */
  waitingCount(): number {
    return this.waiting().length;
  }

  async webSocketMessage(): Promise<void> {
    // Nothing to say but ping, which is answered without waking the object.
  }

  async webSocketClose(ws: WebSocket, code: number): Promise<void> {
    close(ws, code === 1005 ? 1000 : code, "left");
    const { since, matching, replaced } = attachment(ws);
    if (!matching && !replaced) await this.record(since, false);
  }

  /** The `waiting` frame, to a player nobody was there for. One paired meanwhile needs none. */
  private async tellWhatToExpect(ws: WebSocket): Promise<void> {
    const outlook = await this.outlook();
    if (ws.readyState !== WebSocket.OPEN || attachment(ws).matching) return;
    try {
      ws.send(JSON.stringify({ t: "waiting", ...outlook }));
    } catch {
      // Gone.
    }
  }

  /** What to expect now. Whatever cannot be read is not said: a player waits all the same. */
  private async outlook(): Promise<Outlook> {
    const now = Date.now();
    const outlook: Outlook = { players: null, wait: null };
    try {
      outlook.wait = usualWait(await this.searches(), now);
      if (!this.counted || now - this.counted.at > countLasts) this.counted = { players: await playersToday(this.env.DB, now), at: now };
      outlook.players = this.counted.players;
    } catch (e) {
      console.error(`Random Match's outlook failed: ${e}`);
    }
    return outlook;
  }

  private async searches(): Promise<Search[]> {
    return (await this.ctx.storage.get<Search[]>("searches")) ?? [];
  }

  /** Keeps how a search that began at `since`, with nobody waiting, went. */
  private async record(since: number, matched: boolean): Promise<void> {
    const ended = Date.now();
    await this.ctx.storage.put("searches", remember(await this.searches(), { waited: ended - since, matched, ended }));
  }

  /** Pairs everyone it can, two at a time, oldest first. One pairing runs at once; a socket that
   *  arrives meanwhile is seen when it finishes. */
  private async pair(): Promise<void> {
    if (this.pairing) {
      this.again = true;
      return;
    }
    this.pairing = true;
    try {
      do {
        this.again = false;
        for (let pair = this.nextPair(); pair; pair = this.nextPair()) {
          const [black, white] = pair;
          for (const ws of pair) ws.serializeAttachment({ ...(ws.deserializeAttachment() as Waiting), matching: true });
          const code = await this.createGame(attachment(black).player, attachment(white).player);
          if (!code) {
            for (const ws of pair) close(ws, 1011, "couldn't make the game");
            continue;
          }
          for (const ws of pair) {
            try {
              ws.send(JSON.stringify({ t: "matched", code }));
            } catch {
              // Gone: the game waits for them all the same.
            }
            close(ws, 1000, "matched");
          }
          // Black's search alone: they came first, and White found them there.
          await this.record(attachment(black).since, true);
        }
      } while (this.again);
    } finally {
      this.pairing = false;
    }
  }

  private waiting(): WebSocket[] {
    const seen = new Set<string>();
    return this.ctx
      .getWebSockets()
      .filter((ws) => ws.readyState === WebSocket.OPEN && !attachment(ws).matching)
      .sort((a, b) => attachment(a).since - attachment(b).since)
      .filter((ws) => {
        const { player } = attachment(ws);
        if (seen.has(player)) return false;
        seen.add(player);
        return true;
      });
  }

  /** The two who have waited longest: the first is Black. */
  private nextPair(): [WebSocket, WebSocket] | null {
    const [first, second] = this.waiting();
    return first && second ? [first, second] : null;
  }

  private async createGame(black: string, white: string): Promise<string | null> {
    for (let attempt = 0; attempt < 5; attempt++) {
      const code = newCode();
      const game = await this.env.GAME.get(this.env.GAME.idFromName(code)).create(crypto.randomUUID(), code, black, white);
      if (game) return code;
    }
    return null;
  }
}

function attachment(ws: WebSocket): Waiting {
  return ws.deserializeAttachment() as Waiting;
}

function close(ws: WebSocket, code: number, reason: string): void {
  try {
    ws.close(code, reason);
  } catch {
    // Already closed.
  }
}
