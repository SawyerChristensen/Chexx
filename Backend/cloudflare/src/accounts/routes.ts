// The requests about players (CLOUDFLARE_PLAN.md §4.1): signing in and linking, the player's own
// profile, achievements, photo and devices, deleting the account, another player's profile, and the
// leaderboard.

import { checkProof } from "../auth/proofs";
import { deviceSubject, readDeviceSecret } from "../auth/device";
import { SignInError } from "../auth/errors";
import { verifyFirebase } from "../auth/idtokens";
import { issueToken } from "../auth/session";
import { avatarKey, avatarVersion, avatarVersionPattern, isJPEG, maxAvatarBytes } from "../avatar/avatar";
import { deleteAvatars } from "../avatar/bucket";
import type { Env } from "../env";
import { json, notFound, readBody } from "../http";
import { legacyFor } from "../legacy/claim";
import { signInFromToken, type LegacySignIn } from "../legacy/players";
import { cleanName, countingWins, isCountry, isGuest, isPlayerID, isTally, type Account, type Identity } from "./model";
import { AnotherPlayer, link, NoAccount, signIn } from "./signin";
import { AccountStore } from "./store";

/** `POST /v1/session` `{proof, device: {secret}, legacy?: {firebaseIdToken}}`. */
export async function session(request: Request, env: Env): Promise<Response> {
  const body = await readBody(request);
  if (!body) return json({ error: "expected JSON" }, 400);
  try {
    const device: Identity = { kind: "device", subject: await deviceSubject(readDeviceSecret((body.device as { secret?: unknown } | undefined)?.secret)) };
    const proved = await checkProof(body.proof, env);
    const firebaseToken = (body.legacy as { firebaseIdToken?: unknown } | undefined)?.firebaseIdToken;
    let legacy: { uid: string; signIn: LegacySignIn } | undefined;
    if (firebaseToken !== undefined) {
      const person = await verifyFirebase(firebaseToken, env);
      legacy = { uid: person.sub, signIn: signInFromToken(person.firebase ?? {}, person.email ?? null) };
    }
    const store = new AccountStore(env.DB);
    const answer = await signIn(store, { identity: proved.identity, device, alias: proved.alias, picture: proved.picture, legacy, google: proved.google }, legacyFor(env));
    const { token, expires } = await issueToken(answer.player.id, env.SESSION_SECRET);
    return json({ token, expires, player: ownView(answer.player), happened: answer.happened, ...(answer.legacy ? { legacy: answer.legacy } : {}) });
  } catch (e) {
    if (e instanceof SignInError) return json({ error: "badProof", reason: e.message }, 401);
    if (e instanceof NoAccount) return json({ error: "noAccount" }, 404);
    throw e;
  }
}

/** `POST /v1/me/identities` `{proof}`: links Google, Apple or Game Center to this account. */
export async function addIdentity(request: Request, env: Env, player: string): Promise<Response> {
  const body = await readBody(request);
  if (!body) return json({ error: "expected JSON" }, 400);
  try {
    const proved = await checkProof(body.proof, env);
    if (!proved.identity) return json({ error: "nothingToLink" }, 400);
    const answer = await link(new AccountStore(env.DB), player, proved.identity, proved.alias, legacyFor(env), proved.picture);
    // The two accounts became the other one: the app signs in as it from now on.
    const switched = answer.player.id !== player ? await issueToken(answer.player.id, env.SESSION_SECRET) : null;
    return json({ player: ownView(answer.player), happened: answer.happened, ...(switched ?? {}) });
  } catch (e) {
    if (e instanceof SignInError) return json({ error: "badProof", reason: e.message }, 401);
    if (e instanceof AnotherPlayer) return json({ error: "anotherPlayer" }, 409);
    if (e instanceof NoAccount) return json({ error: "signIn" }, 401);
    throw e;
  }
}

export async function me(env: Env, player: string): Promise<Response> {
  const account = await new AccountStore(env.DB).account(player);
  return account ? json(ownView(account)) : json({ error: "signIn" }, 401);
}

/** `PATCH /v1/me` `{name?, country?}`. A Game Center player's name goes back to their alias at
 *  their next sign-in. */
export async function updateMe(request: Request, env: Env, player: string): Promise<Response> {
  const body = await readBody(request);
  if (!body) return json({ error: "expected JSON" }, 400);
  const statements: D1PreparedStatement[] = [];
  if (body.name !== undefined) {
    const name = cleanName(body.name);
    if (!name) return json({ error: "badName" }, 400);
    statements.push(env.DB.prepare("UPDATE players SET name = ? WHERE id = ?").bind(name, player));
  }
  if (body.country !== undefined) {
    if (!isCountry(body.country)) return json({ error: "badCountry" }, 400);
    statements.push(env.DB.prepare("UPDATE players SET country = ? WHERE id = ?").bind(body.country, player));
  }
  if (statements.length) await env.DB.batch(statements);
  return me(env, player);
}

/** `POST /v1/me/achievements` `{unlocked: [...], progress: {totalWins, winningOpenings}, tally?: {id,
 *  wins}}`. The server keeps the union and the larger counts, and adds up the devices' tallies
 *  (`countingWins`), so sending twice is harmless. 2.0 sends no tally. */
export async function reportAchievements(request: Request, env: Env, player: string): Promise<Response> {
  const body = await readBody(request);
  const unlocked = body?.unlocked ?? [];
  const progress = (body?.progress ?? {}) as Record<string, unknown>;
  const wins = progress.totalWins ?? 0;
  const openings = progress.winningOpenings ?? [];
  const tally = body?.tally;
  const isID = (v: unknown) => typeof v === "string" && /^[A-Za-z0-9_.-]{1,64}$/.test(v);
  if (
    !body ||
    !Array.isArray(unlocked) || unlocked.length > 500 || !unlocked.every(isID) ||
    typeof wins !== "number" || !Number.isSafeInteger(wins) || wins < 0 ||
    !Array.isArray(openings) || openings.length > 1000 || !openings.every(isID) ||
    (tally !== undefined && !isTally(tally))
  ) {
    return json({ error: "badAchievements" }, 400);
  }
  const store = new AccountStore(env.DB);
  const account = await store.account(player);
  if (!account) return json({ error: "signIn" }, 401);
  const achievements = { ...account.achievements };
  for (const id of unlocked as string[]) achievements[id] = true;
  const merged = countingWins(account.progress, wins, tally);
  const known = merged.winningOpenings ?? [];
  const all = new Set([...known, ...(openings as string[])]);
  if (all.size !== new Set(known).size) merged.winningOpenings = [...all].sort();
  // Only what the report is about: the app sends an achievement and the count that earned it as two
  // requests at once, and neither may put back what the other has just changed.
  const saves: D1PreparedStatement[] = [];
  if (unlocked.length) saves.push(store.saveAchievements(player, achievements));
  if (wins || openings.length || tally) saves.push(store.saveProgress(player, merged));
  await store.run(saves);
  return json({ achievements, progress: merged });
}

/** `PUT /v1/me/avatar`, a JPEG. */
export async function setAvatar(request: Request, env: Env, player: string): Promise<Response> {
  if (Number(request.headers.get("Content-Length") ?? 0) > maxAvatarBytes) return json({ error: "tooBig" }, 413);
  const bytes = new Uint8Array(await request.arrayBuffer());
  if (bytes.length > maxAvatarBytes) return json({ error: "tooBig" }, 413);
  if (!isJPEG(bytes)) return json({ error: "expectedJPEG" }, 400);
  const account = await new AccountStore(env.DB).account(player);
  if (!account) return json({ error: "signIn" }, 401);
  const version = await avatarVersion(bytes);
  await env.AVATARS.put(avatarKey(player, version), bytes, { httpMetadata: { contentType: "image/jpeg" } });
  await env.DB.prepare("UPDATE players SET avatar = ? WHERE id = ?").bind(version, player).run();
  if (account.avatar && account.avatar !== version) await env.AVATARS.delete(avatarKey(player, account.avatar));
  return json({ version });
}

/** `GET /v1/avatars/<player>/<version>`: no sign-in, and never changes. */
export async function photo(request: Request, env: Env, ctx: ExecutionContext, player: string, version: string): Promise<Response> {
  if (!isPlayerID(player) || !avatarVersionPattern.test(version)) return notFound();
  const key = new Request(new URL(request.url).origin + new URL(request.url).pathname, { method: "GET" });
  const cached = await caches.default.match(key);
  if (cached) return cached;
  // On staging, a photo on the live leaderboard is in production's bucket.
  const object = (await env.AVATARS.get(avatarKey(player, version))) ?? (await env.LIVE_AVATARS?.get(avatarKey(player, version)));
  if (!object) return notFound();
  const response = new Response(await object.arrayBuffer(), { headers: { "Content-Type": "image/jpeg", "Cache-Control": "public, max-age=31536000, immutable" } });
  ctx.waitUntil(caches.default.put(key, response.clone()));
  return response;
}

/** `PUT /v1/me/devices/<token>` `{kind, sandbox, turns}`: Settings ▸ Online Turn Notification. A
 *  device belongs to whoever is signed in on it now. */
export async function putDevice(request: Request, env: Env, player: string, token: string): Promise<Response> {
  const body = await readBody(request);
  const kind = body?.kind ?? "apns";
  if (!isDeviceToken(token) || (kind !== "apns" && kind !== "fcm") || typeof (body?.turns ?? true) !== "boolean" || typeof (body?.sandbox ?? false) !== "boolean") {
    return json({ error: "badDevice" }, 400);
  }
  await env.DB.prepare(
    "INSERT INTO devices (token, player, kind, sandbox, turns, updated) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (token) DO UPDATE SET player = excluded.player, kind = excluded.kind, sandbox = excluded.sandbox, turns = excluded.turns, updated = excluded.updated",
  )
    .bind(token, player, kind, body?.sandbox ? 1 : 0, body?.turns === false ? 0 : 1, Date.now())
    .run();
  return json({ token, kind, sandbox: Boolean(body?.sandbox), turns: body?.turns !== false });
}

export async function deleteDevice(env: Env, player: string, token: string): Promise<Response> {
  await env.DB.prepare("DELETE FROM devices WHERE token = ? AND player = ?").bind(token, player).run();
  return new Response(null, { status: 204 });
}

/** An APNs token is hex; an FCM token is longer and has more in it. */
export function isDeviceToken(value: string): boolean {
  return /^[A-Za-z0-9_:.-]{32,4096}$/.test(value);
}

/** `DELETE /v1/me`: the player, their identities, devices and photos go. Their past results keep
 *  their id, and lose the name with the row. Offered by the app to a 1.x account that has not moved
 *  to Game Center (§3.5). */
export async function deleteMe(env: Env, player: string): Promise<Response> {
  const store = new AccountStore(env.DB);
  await store.run(store.remove(player));
  await deleteAvatars(env.AVATARS, player);
  return new Response(null, { status: 204 });
}

/** `GET /v1/players/<id>`: the opponent, as `PlayerProfile` shows them. */
export async function playerProfile(env: Env, id: string): Promise<Response> {
  if (!isPlayerID(id)) return notFound();
  const account = await new AccountStore(env.DB).account(id);
  return account ? json(publicView(account)) : notFound();
}

/** `GET /v1/leaderboard?limit=100`: the top players by rating, kept 30 s at each Cloudflare location,
 *  with the asking player's own rank and rating, which is not. Staging's is production's: a build from
 *  Xcode shows the live players, and its own games never touch them. */
export async function leaderboard(request: Request, env: Env, ctx: ExecutionContext, player: string): Promise<Response> {
  const db = env.LIVE_DB ?? env.DB;
  const url = new URL(request.url);
  const limit = Math.min(100, Math.max(1, Number(url.searchParams.get("limit")) || 100));
  const key = new Request(`${url.origin}/v1/leaderboard?limit=${limit}`, { method: "GET" });
  let rows: unknown[];
  const cached = await caches.default.match(key);
  if (cached) rows = (await cached.json()) as unknown[];
  else {
    const result = await db.prepare(
      "SELECT id, name, country, elo, avatar, photo_url FROM players WHERE elo IS NOT NULL AND hidden = 0 ORDER BY elo DESC, created ASC LIMIT ?",
    )
      .bind(limit)
      .all<{ id: string; name: string; country: string; elo: number; avatar: string | null; photo_url: string | null }>();
    let rank = 0;
    let previous: number | null = null;
    rows = result.results.map((row, index) => {
      if (row.elo !== previous) rank = index + 1;
      previous = row.elo;
      return { rank, id: row.id, name: row.name, country: row.country, elo: row.elo, avatar: row.avatar, photoURL: row.photo_url };
    });
    ctx.waitUntil(caches.default.put(key, new Response(JSON.stringify(rows), { headers: { "Content-Type": "application/json", "Cache-Control": "public, max-age=30" } })));
  }
  const own = await db.prepare(
    "SELECT elo, (SELECT COUNT(*) FROM players AS other WHERE other.elo > players.elo AND other.hidden = 0) + 1 AS rank FROM players WHERE id = ? AND elo IS NOT NULL",
  )
    .bind(player)
    .first<{ elo: number; rank: number }>();
  return json({ rows, me: own ? { rank: own.rank, elo: own.elo } : null });
}

/** What the player sees of themselves. */
export function ownView(account: Account) {
  return {
    ...publicView(account),
    achievements: account.achievements,
    progress: account.progress,
    // The ways in a player knows of: not the device, nor the 1.x sign-in the claim used.
    identities: [...new Set(account.identities.map((i) => i.kind).filter((kind) => kind !== "device" && kind !== "firebase"))],
    claimed: account.claimed,
    created: account.created,
  };
}

/** What anyone sees of a player. */
export function publicView(account: Account) {
  return {
    id: account.id,
    name: account.name,
    country: account.country,
    elo: account.elo,
    guest: isGuest(account),
    avatar: account.avatar,
    photoURL: account.photoURL,
  };
}
