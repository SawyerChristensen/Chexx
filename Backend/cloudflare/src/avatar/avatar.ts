// A player's photo (CLOUDFLARE_PLAN.md §2.4): a small JPEG in R2 at `<player>/<version>.jpg`, the
// version the first 16 hex digits of its SHA-256. Pocket Poker's checks (`server/src/avatar/avatar.ts`),
// copied: a JPEG, at most 64 KB. Served at `/v1/avatars/<player>/<version>` as immutable, so a new
// photo is a new address and the app's `ImageCache` keeps each one for good. Decision C12.

/** The app sends 128 px; this is far more than that needs. */
export const maxAvatarBytes = 64 * 1024;

/** A photo's version, as `avatarVersion` writes it. */
export const avatarVersionPattern = /^[0-9a-f]{16}$/;

/** The start of the photo's SHA-256. */
export async function avatarVersion(bytes: Uint8Array<ArrayBuffer>): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return Array.from(digest.slice(0, 8), (b) => b.toString(16).padStart(2, "0")).join("");
}

/** Whether `bytes` is a JPEG: the only kind the app sends, and the only kind served. */
export function isJPEG(bytes: Uint8Array): boolean {
  return bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
}

export const avatarKey = (player: string, version: string) => `${player}/${version}.jpg`;

/** Removes every photo a player has, as when the account goes. */
export async function deleteAvatars(bucket: R2Bucket, player: string): Promise<void> {
  const listed = await bucket.list({ prefix: `${player}/` });
  if (listed.objects.length) await bucket.delete(listed.objects.map((o) => o.key));
}
