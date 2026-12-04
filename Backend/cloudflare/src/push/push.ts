// "Your move" notifications (CLOUDFLARE_PLAN.md §2.5): after a move, to the opponent's devices with
// Online Turn Notification on, if the opponent has no socket open to the game. The text is what
// 1.x's `sendMoveNotification` sends; the payload carries the game's code, and 2.0 opens the game
// when the notification is tapped. Each device row says whether it is a build run from Xcode, whose
// token only the APNs sandbox knows.
//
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

export function turnPayload(moverName: string, code: string) {
  return {
    aps: { alert: { title: "Hex Chess", body: `${moverName || "Your opponent"} made a move. It's your turn!` }, sound: "default", "thread-id": `game-${code}` },
    gameId: code,
  };
}

export async function tellTurn(env: PushEnv, player: string, moverName: string, code: string, now = Date.now(), fetcher: typeof fetch = fetch): Promise<void> {
  const devices = await env.DB.prepare("SELECT token, kind, sandbox FROM devices WHERE player = ? AND turns = 1").bind(player).all<{ token: string; kind: string; sandbox: number }>();
  if (!devices.results.length) return;
  const payload = turnPayload(moverName, code);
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
async function keep(db: D1Database, player: string, kind: string, token: string, payload: unknown, now: number): Promise<void> {
  await db.batch([
    db.prepare("INSERT INTO pushes (player, kind, token, payload, at) VALUES (?, ?, ?, ?, ?)").bind(player, kind, token, JSON.stringify(payload), now),
    db.prepare("DELETE FROM pushes WHERE player = ? AND id NOT IN (SELECT id FROM pushes WHERE player = ? ORDER BY id DESC LIMIT 50)").bind(player, player),
  ]);
}

export async function keptPushes(db: D1Database, player: string) {
  const rows = await db.prepare("SELECT kind, token, payload, at FROM pushes WHERE player = ? ORDER BY id").bind(player).all<{ kind: string; token: string; payload: string; at: number }>();
  return rows.results.map((row) => ({ kind: row.kind, token: row.token, payload: JSON.parse(row.payload) as unknown, at: row.at }));
}
