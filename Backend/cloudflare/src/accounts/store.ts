// Players and their identities in D1. Reads are plain queries; every change is a list of
// statements, so a whole sign-in's changes go in one `batch`, which D1 runs as a transaction.

import { START } from "../games/elo";
import { platformKinds, ratedKinds, type Account, type Identity, type IdentityKind, type Progress } from "./model";

interface PlayerRow {
  id: string;
  name: string;
  country: string;
  elo: number | null;
  photo_url: string | null;
  avatar: string | null;
  achievements: string;
  progress: string;
  created: number;
  seen: number;
  claimed: number;
}

export class AccountStore {
  constructor(
    readonly db: D1Database,
    readonly now: number = Date.now(),
  ) {}

  async account(id: string): Promise<Account | null> {
    const [row, identities] = await this.db.batch([
      this.db.prepare("SELECT * FROM players WHERE id = ?").bind(id),
      this.db.prepare("SELECT kind, subject FROM identities WHERE player = ? ORDER BY added, kind").bind(id),
    ]);
    const player = row.results[0] as PlayerRow | undefined;
    return player ? toAccount(player, identities.results as unknown as Identity[]) : null;
  }

  /** The account an identity leads into, or null. */
  async holder(identity: Identity): Promise<Account | null> {
    const row = await this.db.prepare("SELECT player FROM identities WHERE kind = ? AND subject = ?").bind(identity.kind, identity.subject).first<{ player: string }>();
    return row ? this.account(row.player) : null;
  }

  async run(statements: D1PreparedStatement[]): Promise<void> {
    if (statements.length) await this.db.batch(statements);
  }

  // MARK: Statements

  create(id: string, name: string, rated: boolean, identities: Identity[]): D1PreparedStatement[] {
    return [
      this.db.prepare("INSERT INTO players (id, name, elo, created, seen) VALUES (?, ?, ?, ?, ?)").bind(id, name, rated ? START : null, this.now, this.now),
      ...identities.map((identity) => this.give(identity, id)),
    ];
  }

  /** Puts an identity on an account, taking it from any other. A rated way in makes a guest rated;
   *  Game Center or Play Games takes Apple off, since it does Apple's work now (§3.6). */
  add(identity: Identity, player: string): D1PreparedStatement[] {
    const statements = [this.give(identity, player)];
    if (ratedKinds.includes(identity.kind)) {
      statements.push(this.db.prepare("UPDATE players SET elo = COALESCE(elo, ?) WHERE id = ?").bind(START, player));
    }
    if (platformKinds.includes(identity.kind)) statements.push(this.dropApple(player));
    return statements;
  }

  /** Apple and email sign-in come off an account that gets Game Center; Google stays, for Android. */
  dropApple(player: string): D1PreparedStatement {
    return this.db.prepare("DELETE FROM identities WHERE player = ? AND kind = 'apple' AND EXISTS (SELECT 1 FROM identities WHERE player = ? AND kind IN ('gamecenter', 'playgames', 'dev'))").bind(player, player);
  }

  /** Points an identity at an account, taking it from any other. */
  give(identity: Identity, player: string): D1PreparedStatement {
    return this.db
      .prepare("INSERT INTO identities (kind, subject, player, added) VALUES (?, ?, ?, ?) ON CONFLICT (kind, subject) DO UPDATE SET player = excluded.player, added = excluded.added")
      .bind(identity.kind, identity.subject, player, this.now);
  }

  /** Folds `gone` into `kept` and deletes it: `earnings` into the kept account, every way into the
   *  other account and every device of it now leading to the kept one. The rating is never merged. */
  merge(kept: Account, gone: Account, earned: Pick<Account, "achievements" | "progress" | "country">): D1PreparedStatement[] {
    return [
      this.db
        .prepare("UPDATE players SET achievements = ?, progress = ?, country = ?, claimed = MAX(claimed, ?), photo_url = COALESCE(photo_url, ?) WHERE id = ?")
        .bind(JSON.stringify(earned.achievements), JSON.stringify(earned.progress), earned.country, gone.claimed ? 1 : 0, gone.photoURL, kept.id),
      this.db.prepare("UPDATE identities SET player = ? WHERE player = ?").bind(kept.id, gone.id),
      this.db.prepare("UPDATE devices SET player = ? WHERE player = ?").bind(kept.id, gone.id),
      this.db.prepare("DELETE FROM players WHERE id = ?").bind(gone.id),
      this.dropApple(kept.id),
    ];
  }

  /** Removes a player with their identities and devices. Their results keep their id. */
  remove(id: string): D1PreparedStatement[] {
    return [
      this.db.prepare("DELETE FROM identities WHERE player = ?").bind(id),
      this.db.prepare("DELETE FROM devices WHERE player = ?").bind(id),
      this.db.prepare("DELETE FROM players WHERE id = ?").bind(id),
    ];
  }

  rename(id: string, name: string): D1PreparedStatement {
    return this.db.prepare("UPDATE players SET name = ? WHERE id = ?").bind(name, id);
  }

  picture(id: string, url: string): D1PreparedStatement {
    return this.db.prepare("UPDATE players SET photo_url = ? WHERE id = ?").bind(url, id);
  }

  seen(id: string): D1PreparedStatement {
    return this.db.prepare("UPDATE players SET seen = ? WHERE id = ?").bind(this.now, id);
  }

  claimed(id: string): D1PreparedStatement {
    return this.db.prepare("UPDATE players SET claimed = 1 WHERE id = ?").bind(id);
  }

  saveAchievements(id: string, achievements: Account["achievements"]): D1PreparedStatement {
    return this.db.prepare("UPDATE players SET achievements = ? WHERE id = ?").bind(JSON.stringify(achievements), id);
  }

  saveProgress(id: string, progress: Progress): D1PreparedStatement {
    return this.db.prepare("UPDATE players SET progress = ? WHERE id = ?").bind(JSON.stringify(progress), id);
  }
}

function toAccount(row: PlayerRow, identities: Identity[]): Account {
  return {
    id: row.id,
    name: row.name,
    country: row.country,
    elo: row.elo,
    photoURL: row.photo_url,
    avatar: row.avatar,
    achievements: parse<Record<string, boolean>>(row.achievements, {}),
    progress: parse<Progress>(row.progress, {}),
    created: row.created,
    seen: row.seen,
    claimed: row.claimed === 1,
    identities: identities.map((i) => ({ kind: i.kind as IdentityKind, subject: i.subject })),
  };
}

function parse<T>(text: string, fallback: T): T {
  try {
    const value: unknown = JSON.parse(text);
    return typeof value === "object" && value !== null && !Array.isArray(value) ? (value as T) : fallback;
  } catch {
    return fallback;
  }
}
