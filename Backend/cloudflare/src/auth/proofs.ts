// What `POST /v1/session` and `POST /v1/me/identities` send as `proof`, checked: every way in of
// CLOUDFLARE_PLAN.md §3.1. A proof that proves nothing throws `SignInError` (401).
//
//   {kind: "device"}                                    the device's secret alone (sent beside it)
//   {kind: "gamecenter", publicKeyURL, signature, salt, timestamp, teamPlayerID, bundleID, displayName}
//   {kind: "apple", identityToken, nonce}               nonce: the raw one
//   {kind: "google", idToken}
//   {kind: "playgames", serverAuthCode}
//   {kind: "dev", name}                                 only where DEV_AUTH is "true" (.dev.vars)

import type { Identity } from "../accounts/model";
import { cleanName } from "../accounts/model";
import { SignInError } from "./errors";
import { readProof as readGameCenterProof, verifyGameCenter } from "./gamecenter";
import { verifyApple, verifyGoogle, type IdTokenConfig } from "./idtokens";
import { verifyPlayGames, type PlayGamesConfig } from "./playgames";

export interface ProofConfig extends IdTokenConfig, PlayGamesConfig {
  DEV_AUTH?: string;
}

export interface Proved {
  /** Null for a device-only sign-in. */
  identity: Identity | null;
  /** The name a platform player goes by. */
  alias?: string;
  /** The picture of the Google account proved, when its token says. */
  picture?: string;
  /** A Play Games player's Google account, learned on the way. */
  google?: Identity;
}

/** An https link of a sensible length, as the 1.x import takes one (legacy/players.ts). */
function pictureLink(value: string | null | undefined): string | undefined {
  return value && /^https:\/\/\S+$/.test(value) && value.length <= 2048 ? value : undefined;
}

export async function checkProof(value: unknown, config: ProofConfig, now = Date.now()): Promise<Proved> {
  const proof = (typeof value === "object" && value !== null ? value : {}) as Record<string, unknown>;
  switch (proof.kind) {
    case "device":
    case undefined:
      return { identity: null };
    case "gamecenter": {
      const checked = readGameCenterProof(proof);
      const { teamPlayerID } = await verifyGameCenter(checked, config.BUNDLE_ID, now);
      return { identity: { kind: "gamecenter", subject: teamPlayerID }, alias: cleanName(checked.displayName) || undefined };
    }
    case "apple": {
      const person = await verifyApple(proof.identityToken, proof.nonce, config, now);
      return { identity: { kind: "apple", subject: person.sub } };
    }
    case "google": {
      const person = await verifyGoogle(proof.idToken, config, now);
      return { identity: { kind: "google", subject: person.sub }, picture: pictureLink(person.picture) };
    }
    case "playgames": {
      const player = await verifyPlayGames(proof.serverAuthCode, config, now);
      return {
        identity: { kind: "playgames", subject: player.playerId },
        alias: cleanName(player.name) || undefined,
        google: player.googleSub ? { kind: "google", subject: player.googleSub } : undefined,
      };
    }
    case "dev": {
      if (config.DEV_AUTH !== "true") throw new SignInError("development sign-in is off");
      const name = cleanName(proof.name);
      if (!/^[A-Za-z0-9_-]{1,24}$/.test(name)) throw new SignInError("missing name");
      return { identity: { kind: "dev", subject: name }, alias: name };
    }
    default:
      throw new SignInError("unknown proof");
  }
}
