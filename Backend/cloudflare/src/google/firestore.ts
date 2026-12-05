// Firestore's REST API, read-only: one document, or a collection a page at a time. The claim on first
// launch and the nightly sync share it (CLOUDFLARE_PLAN.md §6.2, §6.3), and so does the export
// script. It never writes: 1.x's data stays as 1.x left it.

import type { GoogleAuth } from "./service-account";

export interface FirestoreDocument {
  /** The last part of its path: a `users` document's is the player's uid. */
  id: string;
  /** Its fields, as plain JSON: numbers, strings, booleans, null, arrays and objects. */
  fields: Record<string, unknown>;
  /** When the document was made, in milliseconds, or null if Firestore didn't say. */
  created: number | null;
}

export interface FirestorePage {
  documents: FirestoreDocument[];
  /** Null on the last page. */
  next: string | null;
}

interface RawDocument {
  name?: string;
  fields?: Record<string, Value>;
  createTime?: string;
}

/** How Firestore's REST API writes a value: one key, naming its type. */
export interface Value {
  nullValue?: null;
  booleanValue?: boolean;
  integerValue?: string;
  doubleValue?: number;
  stringValue?: string;
  timestampValue?: string;
  bytesValue?: string;
  referenceValue?: string;
  mapValue?: { fields?: Record<string, Value> };
  arrayValue?: { values?: Value[] };
}

export class Firestore {
  constructor(
    readonly project: string,
    readonly auth: GoogleAuth,
  ) {}

  private base(collection: string): string {
    return `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(this.project)}/databases/(default)/documents/${collection}`;
  }

  /** One document, with only `fields` (Firestore's mask), or null if there's none. */
  async get(collection: string, id: string, fields: string[]): Promise<FirestoreDocument | null> {
    const response = await this.auth.request(`${this.base(collection)}/${encodeURIComponent(id)}?${mask(fields)}`);
    if (response.status === 404) return null;
    return toDocument((await response.json()) as RawDocument);
  }

  /** A page of a collection, in Firestore's own order. */
  async list(collection: string, fields: string[], pageToken: string | null = null, pageSize = 300): Promise<FirestorePage> {
    const query = `pageSize=${pageSize}&${mask(fields)}${pageToken ? `&pageToken=${encodeURIComponent(pageToken)}` : ""}`;
    const response = await this.auth.request(`${this.base(collection)}?${query}`);
    if (response.status === 404) return { documents: [], next: null };
    const body = (await response.json()) as { documents?: RawDocument[]; nextPageToken?: string };
    return { documents: (body.documents ?? []).map(toDocument), next: body.nextPageToken || null };
  }
}

function mask(fields: string[]): string {
  return fields.map((field) => `mask.fieldPaths=${encodeURIComponent(field)}`).join("&");
}

function toDocument(raw: RawDocument): FirestoreDocument {
  const name = raw.name ?? "";
  const created = raw.createTime ? Date.parse(raw.createTime) : NaN;
  return {
    id: decodeURIComponent(name.slice(name.lastIndexOf("/") + 1)),
    fields: plainFields(raw.fields ?? {}),
    created: Number.isFinite(created) ? created : null,
  };
}

export function plainFields(fields: Record<string, Value>): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(fields)) out[key] = plain(value);
  return out;
}

/** A Firestore value as plain JSON. A timestamp becomes its milliseconds; bytes stay base64. */
export function plain(value: Value): unknown {
  if ("integerValue" in value) return Number(value.integerValue);
  if ("doubleValue" in value) return Number(value.doubleValue);
  if ("stringValue" in value) return value.stringValue;
  if ("booleanValue" in value) return value.booleanValue;
  if ("mapValue" in value) return plainFields(value.mapValue?.fields ?? {});
  if ("arrayValue" in value) return (value.arrayValue?.values ?? []).map(plain);
  if ("timestampValue" in value) return Date.parse(value.timestampValue ?? "");
  if ("bytesValue" in value) return value.bytesValue;
  if ("referenceValue" in value) return value.referenceValue;
  return null;
}
