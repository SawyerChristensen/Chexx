// Signing in and linking: CLOUDFLARE_PLAN.md §3.4's table, applied in one D1 transaction, where the
// uncommitted `Account+GameCenter.moveToGameCenter()` takes several Firebase calls and a second
// Firebase app. Every proof has been checked before it gets here (auth/proofs.ts); this decides only
// which account it leads into.

import {
  earnings,
  holds,
  isGuest,
  keepsTheirs,
  newPlayerID,
  platformKinds,
  type Account,
  type Happened,
  type Identity,
} from "./model";
import type { AccountStore } from "./store";
import { noLegacy, type Legacy } from "../legacy/claim";
import type { LegacySignIn } from "../legacy/players";

export interface SignIn {
  /** The way in proved, or null to sign in with the device alone (as its guest, or whoever is
   *  signed in on it). */
  identity: Identity | null;
  /** This device: `{kind: "device", subject: <hash of its secret>}`. */
  device: Identity;
  /** The name a Game Center (or Play Games) player goes by: their alias. */
  alias?: string;
  /** The picture of the Google account proved, which the player then goes by. */
  picture?: string;
  /** A 1.x player's Firebase sign-in, still on the phone: their uid, and what the token says of
   *  their ways in. */
  legacy?: { uid: string; signIn: LegacySignIn };
  /** The Google account behind a Play Games player, when Play Games said. */
  google?: Identity;
}

export interface Answer {
  player: Account;
  happened: Happened;
  /** What became of the 1.x sign-in (§6.2): "claimed", the device is on that account now and the app
   *  signs out of Firebase; "none", 1.x has nothing of this player's to bring (no `users` document),
   *  and the app signs out of Firebase too; "later", Firestore couldn't be read just now, so the app
   *  keeps the Firebase sign-in and sends it again at the next launch. */
  legacy?: "claimed" | "none" | "later";
}

/** An Apple or Google sign-in no account holds: 2.0 makes no new accounts with either (§3.6). */
export class NoAccount extends Error {}
/** Linking a second Game Center (or Play Games) player to one account: that's a sign-in. */
export class AnotherPlayer extends Error {}

export async function signIn(store: AccountStore, request: SignIn, legacy: Legacy = noLegacy): Promise<Answer> {
  if (request.identity && request.google) await bridgeGoogle(store, request.identity, request.google);
  let current = await store.holder(request.device);
  let claim: { happened: Happened | null; legacy: Answer["legacy"] } | null = null;
  if (request.legacy) {
    claim = await joinLegacy(store, current, request.legacy, request.device, legacy);
    current = await store.holder(request.device);
  }

  const identity = request.identity;
  let step: { account: string; happened: Happened };
  if (!identity) step = current ? { account: current.id, happened: "signedIn" } : await create(store, null, request.device, false);
  else if (platformKinds.includes(identity.kind)) step = await platformRules(store, current, identity, request.device);
  else if (identity.kind === "apple" || identity.kind === "google") step = await idTokenSignIn(store, current, identity, request.device);
  else throw new Error(`no sign-in with ${identity.kind}`);

  await settle(store, step.account, identity, request.alias, request.picture);
  let player = (await store.account(step.account))!;
  if (await claimIfImported(store, player, legacy)) player = (await store.account(step.account))!;
  const happened = step.happened === "signedIn" && claim?.happened ? claim.happened : step.happened;
  return { player, happened, ...(claim ? { legacy: claim.legacy } : {}) };
}

/** Adds a way in to the account signed in (`POST /v1/me/identities`). One that already leads to
 *  another account is the same person's: the two become one, by the same rules as Game Center
 *  (decision C15), so the answer may name another account. */
export async function link(store: AccountStore, playerID: string, identity: Identity, alias?: string, legacy: Legacy = noLegacy, picture?: string): Promise<Answer> {
  const current = await store.account(playerID);
  if (!current) throw new NoAccount();
  const holder = await store.holder(identity);
  let step: { account: string; happened: Happened };
  if (holder?.id === current.id) step = { account: current.id, happened: "linked" };
  else if (platformKinds.includes(identity.kind) && current.identities.some((i) => i.kind === identity.kind)) throw new AnotherPlayer();
  else if (!holder) {
    await store.run(store.add(identity, current.id));
    step = { account: current.id, happened: "linked" };
  } else step = await oneOfTwo(store, current, holder);
  await settle(store, step.account, identity, alias, picture);
  let player = (await store.account(step.account))!;
  if (await claimIfImported(store, player, legacy)) player = (await store.account(step.account))!;
  return { player, happened: step.happened };
}

/** §3.4's table, for a device proving Game Center player P (or a Play Games player, or a
 *  development sign-in). */
async function platformRules(store: AccountStore, current: Account | null, p: Identity, device: Identity): Promise<{ account: string; happened: Happened }> {
  const holder = await store.holder(p);
  // This device's account holds P: nothing changes.
  if (current && holds(current, p)) return { account: current.id, happened: "signedIn" };
  // It holds another player: the device switches to P's account (or a new one). This account's
  // achievements leave the device with it; the account stays its player's.
  if (current && current.identities.some((i) => i.kind === p.kind)) {
    if (!holder) return create(store, p, device, true);
    await store.run([store.give(device, holder.id)]);
    return { account: holder.id, happened: "switched" };
  }
  // No account holds P: P joins this device's account.
  if (!holder) {
    if (!current) return create(store, p, device, true);
    await store.run(store.add(p, current.id));
    return { account: current.id, happened: "linked" };
  }
  if (!current) {
    await store.run([store.give(device, holder.id)]);
    return { account: holder.id, happened: "switched" };
  }
  return oneOfTwo(store, current, holder);
}

/** Two accounts of one person's: `current`, signed in here, and `holder`, which the proof leads
 *  to. A guest gives way; otherwise the older one with a profile is kept and the other folded in. */
async function oneOfTwo(store: AccountStore, current: Account, holder: Account): Promise<{ account: string; happened: Happened }> {
  if (isGuest(current)) {
    // The guest goes; nothing of theirs is kept.
    await store.run(giveWay(store, current, holder));
    return { account: holder.id, happened: "switched" };
  }
  if (keepsTheirs(holder, current)) {
    await store.run(store.merge(holder, current, earnings(current, holder)));
    return { account: holder.id, happened: "merged" };
  }
  await store.run(store.merge(current, holder, earnings(holder, current)));
  return { account: current.id, happened: "merged" };
}

/** Signing in with Apple or Google: only a 1.x player's account, brought back. */
async function idTokenSignIn(store: AccountStore, current: Account | null, identity: Identity, device: Identity): Promise<{ account: string; happened: Happened }> {
  const holder = await store.holder(identity);
  if (!holder) throw new NoAccount();
  if (current?.id === holder.id) return { account: holder.id, happened: "signedIn" };
  // "Guests keep nothing" (`FirebaseAccountBackend.signIn(with:)`): the device moves, the guest goes.
  if (current && isGuest(current)) await store.run(giveWay(store, current, holder));
  else await store.run([store.give(device, holder.id)]);
  return { account: holder.id, happened: "switched" };
}

/** The claim on first launch (§6.2): the device joins the 1.x account its Firebase sign-in names,
 *  brought over from Firestore there and then if the import hasn't. A guest here gives way to it; a
 *  real account here is the same person's, and the two become one. `claimIfImported` then brings it
 *  up to date and marks it claimed. */
async function joinLegacy(
  store: AccountStore,
  current: Account | null,
  claim: { uid: string; signIn: LegacySignIn },
  device: Identity,
  legacy: Legacy,
): Promise<{ happened: Happened | null; legacy: Answer["legacy"] }> {
  const firebase: Identity = { kind: "firebase", subject: claim.uid };
  let imported = await store.holder(firebase);
  if (!imported) {
    const brought = await legacy.bringIn(claim.uid, claim.signIn);
    if (brought !== "done") return { happened: null, legacy: brought };
    imported = await store.holder(firebase);
    if (!imported) return { happened: null, legacy: "later" };
  }
  let happened: Happened | null = null;
  if (current?.id === imported.id) happened = null;
  else if (!current) {
    await store.run([store.give(device, imported.id)]);
    happened = "switched";
  } else happened = (await oneOfTwo(store, current, imported)).happened;
  return { happened, legacy: "claimed" };
}

/** The first time a 2.0 device lands on an account the import brought over, by whichever way in,
 *  1.x's latest comes along (§6.2, step 4) and the account is marked claimed (step 5): 2.0 owns it
 *  from then on, and the nightly sync leaves it alone. Whether it changed anything. */
async function claimIfImported(store: AccountStore, account: Account, legacy: Legacy): Promise<boolean> {
  if (account.claimed) return false;
  const uids = account.identities.filter((i) => i.kind === "firebase").map((i) => i.subject);
  if (!uids.length) return false;
  for (const uid of uids) await legacy.refresh(uid);
  await store.run([store.claimed(account.id)]);
  return true;
}

/** A Play Games player and the Google account behind them are one person (§3.4): the bridge from
 *  an iPhone account that linked Google to Android. The first of the two to have an account takes
 *  the other in, so the table below finds that account. */
async function bridgeGoogle(store: AccountStore, player: Identity, google: Identity): Promise<void> {
  const [byPlayer, byGoogle] = await Promise.all([store.holder(player), store.holder(google)]);
  if (!byPlayer && byGoogle && !byGoogle.identities.some((i) => i.kind === player.kind)) await store.run(store.add(player, byGoogle.id));
  else if (byPlayer && !byGoogle) await store.run(store.add(google, byPlayer.id));
}

async function create(store: AccountStore, identity: Identity | null, device: Identity, rated: boolean): Promise<{ account: string; happened: Happened }> {
  const id = newPlayerID();
  await store.run(store.create(id, "", rated, identity ? [identity, device] : [device]));
  return { account: id, happened: "new" };
}

/** Moves a guest's ways in (its device) to `holder`, and deletes the guest. */
function giveWay(store: AccountStore, guest: Account, holder: Account): D1PreparedStatement[] {
  return [
    store.db.prepare("UPDATE identities SET player = ? WHERE player = ?").bind(holder.id, guest.id),
    store.db.prepare("UPDATE devices SET player = ? WHERE player = ?").bind(holder.id, guest.id),
    store.db.prepare("DELETE FROM players WHERE id = ?").bind(guest.id),
    store.dropApple(holder.id),
  ];
}

/** A Game Center player goes by their alias, whichever account they end in: a 1.x name gives way to
 *  it, and so does a name changed elsewhere, at the next sign-in (`takeGameCenterName`). Linking or
 *  signing in with Google keeps that account's picture, which the apps show ahead of Game Center's. */
async function settle(store: AccountStore, account: string, identity: Identity | null, alias?: string, picture?: string): Promise<void> {
  const statements = [store.seen(account)];
  if (alias && identity && platformKinds.includes(identity.kind)) statements.push(store.rename(account, alias));
  if (picture && identity?.kind === "google") statements.push(store.picture(account, picture));
  await store.run(statements);
}
