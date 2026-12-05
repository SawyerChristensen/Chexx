// Firebase's sign-ins, through the Identity Toolkit API, read-only: every one a page at a time (the
// export, CLOUDFLARE_PLAN.md §6.1), or a few by uid (the nightly sync, for a `users` document that has
// no row yet, §6.3). Needs the Firebase Authentication Viewer role.

import type { GoogleAuth } from "./service-account";

/** A sign-in, as Identity Toolkit describes it (the fields this reads). */
export interface FirebaseUser {
  localId: string;
  email?: string;
  displayName?: string;
  /** Milliseconds since 1970, as a string. */
  createdAt?: string;
  disabled?: boolean;
  /** One a way in: `apple.com`, `google.com`, `password`, `gc.apple.com`. None for a guest. */
  providerUserInfo?: { providerId?: string; rawId?: string; federatedId?: string; email?: string }[];
}

export class FirebaseSignIns {
  constructor(
    readonly project: string,
    readonly auth: GoogleAuth,
  ) {}

  private base(): string {
    return `https://identitytoolkit.googleapis.com/v1/projects/${encodeURIComponent(this.project)}`;
  }

  /** A page of every sign-in (`accounts:batchGet`), at most 1,000. */
  async page(pageToken: string | null = null): Promise<{ users: FirebaseUser[]; next: string | null }> {
    const response = await this.auth.request(`${this.base()}/accounts:batchGet?maxResults=1000${pageToken ? `&nextPageToken=${encodeURIComponent(pageToken)}` : ""}`);
    const body = (await response.json()) as { users?: FirebaseUser[]; nextPageToken?: string };
    // The last page says so by leaving the token out, or by repeating it with no users.
    const users = body.users ?? [];
    return { users, next: users.length && body.nextPageToken ? body.nextPageToken : null };
  }

  /** The sign-ins of these uids (`accounts:lookup`); one that's gone is left out. */
  async lookup(uids: string[]): Promise<FirebaseUser[]> {
    const found: FirebaseUser[] = [];
    for (let i = 0; i < uids.length; i += 100) {
      const response = await this.auth.request(`${this.base()}/accounts:lookup`, { method: "POST", body: { localId: uids.slice(i, i + 100) } });
      if (response.status === 404) continue;
      found.push(...(((await response.json()) as { users?: FirebaseUser[] }).users ?? []));
    }
    return found;
  }
}
