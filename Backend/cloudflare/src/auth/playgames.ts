// Play Games sign-in, for Android (CLOUDFLARE_PLAN.md §3.1, §8): the app sends a server auth code
// from `requestServerSideAccess`; the Worker trades it at Google's token endpoint for an access token,
// with the game server's OAuth client, and asks Play Games who the player is. Asked with the
// `openid` scope, the answer carries a Google ID token too, whose `sub` joins the player to an
// iPhone account that linked Google (§3.4).
//
// Written from Google's documents; to be checked against "Server-side access to Google Play Games
// Services" when Android starts. Without the client (PLAY_GAMES_CLIENT_ID and the secret
// PLAY_GAMES_CLIENT_SECRET) it signs nobody in.

import { SignInError } from "./errors";
import { googleKeys } from "./idtokens";
import { verifyIdToken, type Fetcher } from "./jwt";

export interface PlayGamesConfig {
  PLAY_GAMES_CLIENT_ID?: string;
  PLAY_GAMES_CLIENT_SECRET?: string;
}

export interface PlayGamesPlayer {
  playerId: string;
  name?: string;
  /** The Google account behind the player, if the app asked for `openid`. */
  googleSub?: string;
}

export async function verifyPlayGames(code: unknown, config: PlayGamesConfig, now = Date.now(), fetcher: typeof fetch = fetch): Promise<PlayGamesPlayer> {
  if (!config.PLAY_GAMES_CLIENT_ID || !config.PLAY_GAMES_CLIENT_SECRET) throw new SignInError("Play Games sign-in is off");
  if (typeof code !== "string" || !code || code.length > 2048) throw new SignInError("missing server auth code");
  const tokens = await fetcher("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      code,
      client_id: config.PLAY_GAMES_CLIENT_ID,
      client_secret: config.PLAY_GAMES_CLIENT_SECRET,
      grant_type: "authorization_code",
      redirect_uri: "",
    }),
  });
  if (!tokens.ok) throw new SignInError("Google refused the server auth code");
  const { access_token, id_token } = (await tokens.json()) as { access_token?: unknown; id_token?: unknown };
  if (typeof access_token !== "string") throw new SignInError("Google sent no access token");

  const me = await fetcher("https://games.googleapis.com/games/v1/players/me", { headers: { Authorization: `Bearer ${access_token}` } });
  if (!me.ok) throw new SignInError("Play Games wouldn't say who the player is");
  const player = (await me.json()) as { playerId?: unknown; displayName?: unknown };
  if (typeof player.playerId !== "string" || !player.playerId) throw new SignInError("Play Games named nobody");

  let googleSub: string | undefined;
  if (typeof id_token === "string") {
    const asFetcher: Fetcher = (url) => fetcher(url);
    const claims = await verifyIdToken(id_token, { jwks: googleKeys, issuers: ["accounts.google.com", "https://accounts.google.com"], audiences: [config.PLAY_GAMES_CLIENT_ID] }, now, asFetcher);
    googleSub = claims.sub as string;
  }
  return { playerId: player.playerId, name: typeof player.displayName === "string" ? player.displayName : undefined, googleSub };
}
