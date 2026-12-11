// Notifications about a game (CLOUDFLARE_PLAN.md §2.5), to a player's devices with Online Turn
// Notification on, if the player has no socket open to the game: the opponent moved and it is their
// turn, or that move ended the game; the opponent resigned, offered a draw, or accepted theirs. A
// draw declined tells nobody: nothing waits on the player who offered it.
//
// The words are keys in the app's string catalog (`HexChess/Resources/Localizable.xcstrings`), so a
// phone shows them in its own language (`loc-key`, with the opponent's name in `loc-args`). `body` is
// the English, for `GET /v1/dev/pushes` and for Android. `Tests/Support/Wire/pushes.json` holds every
// one, and the app's tests check that its catalog has each in every language it speaks. The payload
// carries the game's code, and 2.0 opens the game when the notification is tapped. A game's
// notifications share one collapse id: the newest replaces the last.
//
// A move's notification (`turn`, `over`) sounds as a piece put down: `notification_move.caf`, which
// the app carries (`HexChess/Resources/NotificationSounds`); a build without it plays the phone's
// own sound. The app shows it without its sound while it is open, since the app plays the piece
// itself. A resignation, the player's win, sounds as the game's win (`notification_win.caf`). A draw
// offered or accepted plays the phone's own sound.
//
// Each device row says whether it is a build run from Xcode, whose token only the APNs sandbox knows.
// With no APNs key (a local run), and for Android while FCM is stubbed, what would have been sent is
// kept in D1's `pushes`, for `GET /v1/dev/pushes`.

import { apnsConfig, sendPush } from "./apns";
import { sendFcm } from "./fcm";

export interface PushEnv {
  DB: D1Database;
  APNS_KEY?: string;
  APNS_KEY_ID?: string;
  TEAM_ID: string;
  BUNDLE_ID: string;
}

/** What a player is told about one of their games. */
export type GameNews = "turn" | "over" | "resigned" | "drawOffered" | "drawAccepted";

/** Each in English, with the opponent's name, and without for an opponent who has none. The turn's
 *  is 1.x's `sendMoveNotification`'s. */
export const newsWords: Record<GameNews, { named: string; unnamed: string }> = {
  turn: { named: "%@ made a move. It's your turn!", unnamed: "Your opponent made a move. It's your turn!" },
  over: { named: "%@ made a move. The game is over.", unnamed: "Your opponent made a move. The game is over." },
  resigned: { named: "%@ resigned. You won!", unnamed: "Your opponent resigned. You won!" },
  drawOffered: { named: "%@ offers a draw.", unnamed: "Your opponent offers a draw." },
  drawAccepted: { named: "%@ accepted your draw offer.", unnamed: "Your opponent accepted your draw offer." },
};

/** The sound each notification plays: a file in the app, or the phone's own. */
export const newsSounds: Record<GameNews, string> = {
  turn: "notification_move.caf",
  over: "notification_move.caf",
  resigned: "notification_win.caf",
  drawOffered: "default",
  drawAccepted: "default",
};

export function newsPayload(news: GameNews, opponentName: string, code: string) {
  const { named, unnamed } = newsWords[news];
  // A function, so that a name with `$&` in it is put in as it is.
  const words = opponentName ? { body: named.replace("%@", () => opponentName), "loc-key": named, "loc-args": [opponentName] } : { body: unnamed, "loc-key": unnamed };
  return {
    aps: { alert: { title: "Hex Chess", ...words }, sound: newsSounds[news], "thread-id": `game-${code}` },
    gameId: code,
  };
}

export async function tell(env: PushEnv, player: string, news: GameNews, opponentName: string, code: string, now = Date.now(), fetcher: typeof fetch = fetch): Promise<void> {
  const devices = await env.DB.prepare("SELECT token, kind, sandbox FROM devices WHERE player = ? AND turns = 1").bind(player).all<{ token: string; kind: string; sandbox: number }>();
  if (!devices.results.length) return;
  const payload = newsPayload(news, opponentName, code);
  const config = apnsConfig(env);
  for (const device of devices.results) {
    if (device.kind === "apns" && config) {
      const result = await sendPush(config, { token: device.token, sandbox: device.sandbox === 1 }, { payload, collapseId: `game-${code}`, lasts: 24 * 60 * 60, priority: 10 }, now, fetcher);
      // The app was deleted, or the token is another app's: stop sending to it.
      if (result === "gone") await env.DB.prepare("DELETE FROM devices WHERE token = ?").bind(device.token).run();
      continue;
    }
    if (device.kind === "fcm") sendFcm();
    await keep(env.DB, player, device.kind, device.token, payload, now);
  }
}

/** Keeps a notification nothing could send, the last 50 a player. */
export async function keep(db: D1Database, player: string, kind: string, token: string, payload: unknown, now: number): Promise<void> {
  await db.batch([
    db.prepare("INSERT INTO pushes (player, kind, token, payload, at) VALUES (?, ?, ?, ?, ?)").bind(player, kind, token, JSON.stringify(payload), now),
    db.prepare("DELETE FROM pushes WHERE player = ? AND id NOT IN (SELECT id FROM pushes WHERE player = ? ORDER BY id DESC LIMIT 50)").bind(player, player),
  ]);
}

export async function keptPushes(db: D1Database, player: string) {
  const rows = await db.prepare("SELECT kind, token, payload, at FROM pushes WHERE player = ? ORDER BY id").bind(player).all<{ kind: string; token: string; payload: string; at: number }>();
  return rows.results.map((row) => ({ kind: row.kind, token: row.token, payload: JSON.parse(row.payload) as unknown, at: row.at }));
}
