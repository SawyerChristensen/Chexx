// The nightly cron (wrangler.toml `crons`): guests nobody has used for 180 days go (§3.3), with their
// photos, and so do pushes kept for `/v1/dev/pushes` over a week old. Rated players stay until they
// delete their account.

import { deleteAvatars } from "../avatar/bucket";
import type { Env } from "../env";

const day = 24 * 60 * 60 * 1000;
/** A guest nobody has signed in as for this long goes. */
export const guestLife = 180 * day;

export async function sweep(env: Env, now: number): Promise<{ guests: number }> {
  const cutoff = now - guestLife;
  const stale = await env.DB.prepare("SELECT id, avatar FROM players WHERE elo IS NULL AND seen < ? LIMIT 1000").bind(cutoff).all<{ id: string; avatar: string | null }>();
  const ids = stale.results.map((row) => row.id);
  for (let i = 0; i < ids.length; i += 50) {
    const some = ids.slice(i, i + 50);
    const marks = some.map(() => "?").join(", ");
    await env.DB.batch([
      env.DB.prepare(`DELETE FROM identities WHERE player IN (${marks})`).bind(...some),
      env.DB.prepare(`DELETE FROM devices WHERE player IN (${marks})`).bind(...some),
      env.DB.prepare(`DELETE FROM players WHERE id IN (${marks}) AND elo IS NULL`).bind(...some),
    ]);
  }
  for (const row of stale.results) if (row.avatar) await deleteAvatars(env.AVATARS, row.id);
  await env.DB.prepare("DELETE FROM pushes WHERE at < ?").bind(now - 7 * day).run();
  return { guests: ids.length };
}
