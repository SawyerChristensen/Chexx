// Photos in the bucket (CLOUDFLARE_PLAN.md §2.4), kept apart from avatar.ts's checks so that those
// also load in Node, for the import script.

import { avatarKey } from "./avatar";

/** Puts a checked JPEG at its version's key. */
export async function putAvatar(bucket: R2Bucket, player: string, version: string, bytes: Uint8Array): Promise<void> {
  await bucket.put(avatarKey(player, version), bytes, { httpMetadata: { contentType: "image/jpeg" } });
}

/** Removes every photo a player has, as when the account goes. */
export async function deleteAvatars(bucket: R2Bucket, player: string): Promise<void> {
  const listed = await bucket.list({ prefix: `${player}/` });
  if (listed.objects.length) await bucket.delete(listed.objects.map((o) => o.key));
}
