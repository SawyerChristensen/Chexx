// The one way the Worker reads 1.x's Firebase (CLOUDFLARE_PLAN.md §6.2, §6.3): the claim on first
// launch reads one `users` document, the nightly sync reads them all and looks up the sign-ins of the
// ones it hasn't seen. Both build it here, from the secret GOOGLE_SERVICE_KEY. Without the secret
// (on the Mac, and in every test that doesn't make one) there is no Firebase to read.

import { Firestore } from "../google/firestore";
import { GoogleAuth, readServiceKey, type GoogleFetch } from "../google/service-account";
import { FirebaseSignIns } from "../google/sign-ins";
import { documentFrom, userFields, type LegacyDocument } from "./players";

export interface LegacyFirebase {
  firestore: Firestore;
  signIns: FirebaseSignIns;
}

export function legacyFirebase(env: { GOOGLE_SERVICE_KEY?: string; FIREBASE_PROJECT: string }, fetcher?: GoogleFetch): LegacyFirebase | null {
  if (!env.GOOGLE_SERVICE_KEY) return null;
  const auth = new GoogleAuth(readServiceKey(env.GOOGLE_SERVICE_KEY), undefined, fetcher);
  return { firestore: new Firestore(env.FIREBASE_PROJECT, auth), signIns: new FirebaseSignIns(env.FIREBASE_PROJECT, auth) };
}

/** `users/{uid}`, or null if 1.x has none. Throws `GoogleUnavailable` when Google can't be read. */
export async function readUser(firebase: LegacyFirebase, uid: string): Promise<LegacyDocument | null> {
  const document = await firebase.firestore.get("users", uid, userFields);
  return document ? documentFrom(document) : null;
}
