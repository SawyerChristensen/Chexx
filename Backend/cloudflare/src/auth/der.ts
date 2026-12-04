// Copied from Pocket Poker's Worker (`server/src/auth/der.ts`), unchanged.
// Just enough of X.509 to check the certificates that sign a Game Center player in and sign App Store
// transactions: the part the issuer signed and its signature, the two names, the public key (in the
// SubjectPublicKeyInfo form WebCrypto imports) and its curve, the dates it's good between, and which
// extensions it carries. Anything else in a certificate is stepped over.

interface Element {
  tag: number;
  /** Where the element starts, header included. */
  start: number;
  contentStart: number;
  end: number;
}

function read(bytes: Uint8Array, offset: number): Element {
  if (offset + 2 > bytes.length) throw new Error("truncated DER");
  const tag = bytes[offset];
  let length = bytes[offset + 1];
  let contentStart = offset + 2;
  if (length & 0x80) {
    const count = length & 0x7f;
    if (count === 0 || count > 4) throw new Error("unsupported DER length");
    length = 0;
    for (let i = 0; i < count; i++) length = length * 256 + bytes[contentStart + i];
    contentStart += count;
  }
  const end = contentStart + length;
  if (end > bytes.length) throw new Error("truncated DER");
  return { tag, start: offset, contentStart, end };
}

function children(bytes: Uint8Array, parent: Element): Element[] {
  const result: Element[] = [];
  for (let offset = parent.contentStart; offset < parent.end; ) {
    const child = read(bytes, offset);
    result.push(child);
    offset = child.end;
  }
  return result;
}

function slice(bytes: Uint8Array, element: Element): Uint8Array<ArrayBuffer> {
  return new Uint8Array(bytes.slice(element.start, element.end));
}

function content(bytes: Uint8Array, element: Element): Uint8Array<ArrayBuffer> {
  return new Uint8Array(bytes.slice(element.contentStart, element.end));
}

export interface CertificateInfo {
  /** The whole certificate, DER. */
  der: Uint8Array<ArrayBuffer>;
  /** What the issuer signed: the TBSCertificate, header included. */
  signed: Uint8Array<ArrayBuffer>;
  /** The issuer's signature algorithm, as an OID: "1.2.840.10045.4.3.3" is ECDSA with SHA-384. */
  signatureAlgorithm: string;
  /** The issuer's signature over `signed`, as it's stored: DER, for ECDSA. */
  signature: Uint8Array<ArrayBuffer>;
  /** The issuer's and subject's names, DER, to be compared whole. */
  issuer: Uint8Array<ArrayBuffer>;
  subject: Uint8Array<ArrayBuffer>;
  spki: Uint8Array<ArrayBuffer>;
  /** The key's algorithm ("1.2.840.10045.2.1" for an EC key) and, for an EC key, its curve's OID. */
  keyAlgorithm: string;
  curve: string | null;
  notBefore: Date;
  notAfter: Date;
  /** The OIDs of the extensions it carries. */
  extensions: Set<string>;
  /** Whether it may sign other certificates: basic constraints with cA set. */
  isAuthority: boolean;
}

const basicConstraints = "2.5.29.19";

export function parseCertificate(der: Uint8Array): CertificateInfo {
  const certificate = read(der, 0);
  const [tbs, algorithm, signature] = children(der, certificate);
  if (!tbs || !algorithm || !signature || signature.tag !== 0x03) throw new Error("not a certificate");
  const fields = children(der, tbs);
  // An explicit version, [0], comes first when present.
  const offset = fields[0].tag === 0xa0 ? 1 : 0;
  const issuer = fields[offset + 2];
  const validity = fields[offset + 3];
  const subject = fields[offset + 4];
  const spki = fields[offset + 5];
  if (!validity || !spki || validity.tag !== 0x30 || spki.tag !== 0x30) throw new Error("not a certificate");
  const [notBefore, notAfter] = children(der, validity).map((time) => readTime(der, time));

  const [keyAlgorithm] = children(der, spki);
  const [keyOID, parameters] = children(der, keyAlgorithm);

  const extensions = new Set<string>();
  let isAuthority = false;
  const wrapper = fields.slice(offset + 6).find((field) => field.tag === 0xa3);
  if (wrapper) {
    const [list] = children(der, wrapper);
    for (const extension of children(der, list)) {
      const parts = children(der, extension);
      const oid = readOID(der, parts[0]);
      extensions.add(oid);
      if (oid === basicConstraints) {
        const value = parts[parts.length - 1];
        const inner = content(der, value);
        const [first] = children(inner, read(inner, 0));
        isAuthority = first?.tag === 0x01 && inner[first.contentStart] !== 0;
      }
    }
  }

  const bits = content(der, signature);
  return {
    der: new Uint8Array(der.slice(0, certificate.end)),
    signed: slice(der, tbs),
    signatureAlgorithm: readOID(der, children(der, algorithm)[0]),
    // A BIT STRING's first byte is its count of unused bits: none, in a signature.
    signature: bits.slice(1),
    issuer: slice(der, issuer),
    subject: slice(der, subject),
    spki: slice(der, spki),
    keyAlgorithm: readOID(der, keyOID),
    curve: parameters?.tag === 0x06 ? readOID(der, parameters) : null,
    notBefore,
    notAfter,
    extensions,
    isAuthority,
  };
}

function readOID(bytes: Uint8Array, element: Element): string {
  if (element.tag !== 0x06) throw new Error("expected an OID");
  const parts: number[] = [];
  let value = 0;
  for (let i = element.contentStart; i < element.end; i++) {
    value = value * 128 + (bytes[i] & 0x7f);
    if (!(bytes[i] & 0x80)) {
      parts.push(value);
      value = 0;
    }
  }
  const first = parts.shift() ?? 0;
  const head = first < 80 ? [Math.floor(first / 40), first % 40] : [2, first - 80];
  return [...head, ...parts].join(".");
}

function readTime(bytes: Uint8Array, element: Element): Date {
  const text = new TextDecoder().decode(bytes.slice(element.contentStart, element.end));
  const utc = element.tag === 0x17;
  const match = (utc ? /^(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/ : /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})Z$/).exec(text);
  if (!match) throw new Error("unreadable certificate date");
  let year = Number(match[1]);
  if (utc) year += year >= 50 ? 1900 : 2000;
  return new Date(Date.UTC(year, Number(match[2]) - 1, Number(match[3]), Number(match[4]), Number(match[5]), Number(match[6])));
}

/** An ECDSA signature as a certificate stores it (a DER SEQUENCE of r and s) in the form WebCrypto
 *  checks: r and s side by side, each `size` bytes. */
export function ecdsaSignatureToRaw(der: Uint8Array, size: number): Uint8Array<ArrayBuffer> {
  const [r, s] = children(der, read(der, 0));
  if (!r || !s || r.tag !== 0x02 || s.tag !== 0x02) throw new Error("not an ECDSA signature");
  const raw = new Uint8Array(size * 2);
  [r, s].forEach((integer, index) => {
    let value = der.slice(integer.contentStart, integer.end);
    // A leading zero only keeps a DER INTEGER positive.
    while (value.length > size && value[0] === 0) value = value.slice(1);
    if (value.length > size) throw new Error("ECDSA signature too long");
    raw.set(value, index * size + size - value.length);
  });
  return raw;
}

/** DER as served, or PEM text around it. */
export function certificateBytes(body: Uint8Array): Uint8Array {
  const text = new TextDecoder().decode(body.slice(0, 64));
  if (!text.startsWith("-----BEGIN")) return body;
  const base64 = new TextDecoder()
    .decode(body)
    .replace(/-----[^-]+-----/g, "")
    .replace(/\s+/g, "");
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
}
