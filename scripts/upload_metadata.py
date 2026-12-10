#!/usr/bin/env python3
"""Upload App Store Connect and Game Center localizations for Hex Chess.

Reads scripts/metadata.json and pushes it to App Store Connect, for every locale
in _meta.locales:

- `app_info`: the App Store page's name and subtitle (appInfoLocalizations, on
  the app info being prepared for review);
- `version_localizations`: the version's What's New, description, keywords and
  promotional text (appStoreVersionLocalizations);
- `achievements`: each Game Center achievement's title and two descriptions.

What a null means depends on the field:

- In whats_new and the achievements, null means "not translated yet": that locale
  is skipped. Fill it in first (ask Claude Code, or pass --translate to call the
  Anthropic API directly).
- In description, keywords and promotional_text, and in app_info's name and
  subtitle, null means "keep what the store has". A locale that already has a page
  inherits description, keywords and promotional text from the previous App Store
  version, and keeps its live name and subtitle. These are null for every locale
  that had a page before this file kept them, en included.

Wherever metadata.json gives a value, it's written only where it differs from the
live one, so an unchanged locale is left alone.

--only and --fields narrow a run to some locales (as metadata.json or the store
names them) and some fields. Nothing else in the file is written or inherited, so
a change half made elsewhere in it stays off the store. Each value written is
printed beside the one it replaces, and App Store Connect's answer must hold it.

A locale new to the store (in _meta.locales, with no page in App Store Connect
yet) has nothing to inherit, so metadata.json gives it a name, subtitle,
description and keywords of its own. It's created with those, and with en-US's
support URL, marketing URL and privacy policy URL. A new locale without a name,
description or keywords is skipped with a warning rather than created half
empty, and --whats-new-only never creates one.

Usage:
    python upload_metadata.py                   # upload what's in metadata.json
    python upload_metadata.py --dry-run         # GET only; print each POST/PATCH it would make
    python upload_metadata.py --version 1.2.0   # target a specific App Store version
    python upload_metadata.py --translate       # auto-fill missing locales via Claude API first
    python upload_metadata.py --translate-only  # fill JSON via Claude API, don't upload
    python upload_metadata.py --whats-new-only  # push only whatsNew to existing pages, skip everything else
    python upload_metadata.py --skip-whats-new  # everything but whatsNew, while the release still changes
    python upload_metadata.py --only fi,es-MX --fields name,subtitle --dry-run  # just these

Requires env vars (load from ~/.appstoreconnect/config.env or your shell):
    ASC_KEY_ID         App Store Connect API key ID (10-char string)
    ASC_ISSUER_ID      App Store Connect issuer ID (UUID)
    ASC_KEY_PATH       Path to the .p8 private key file
    ANTHROPIC_API_KEY  Only required if you pass --translate or --translate-only
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from pathlib import Path
from typing import Any

import jwt
import requests

SCRIPT_DIR = Path(__file__).resolve().parent
METADATA_PATH = SCRIPT_DIR / "metadata.json"
ASC_BASE = "https://api.appstoreconnect.apple.com/v1"

# Where credentials live. Auto-loaded so you never have to `source` them per run.
CONFIG_PATHS = [
    Path("~/.appstoreconnect/config.env").expanduser(),
    SCRIPT_DIR / ".env",
]


def load_config() -> None:
    """Load KEY=VALUE pairs from config.env files into os.environ (no overwrite).

    Zero-dependency .env parser: ignores blank lines and '#' comments, strips
    optional surrounding quotes. Existing environment variables win, so you can
    still override anything inline (e.g. ASC_KEY_ID=... python upload_metadata.py).
    """
    for config_path in CONFIG_PATHS:
        if not config_path.exists():
            continue
        for raw in config_path.read_text().splitlines():
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, _, value = line.partition("=")
            key = key.strip()
            value = value.strip().strip('"').strip("'")
            if key and key not in os.environ:
                os.environ[key] = value

# Xcode locale → App Store Connect locale. Game Center uses the same codes.
# HexChess also ships Bengali (bn), Armenian (hy), and Icelandic (is) in-app, but
# App Store Connect doesn't support those as metadata/Game Center locales, so
# they're intentionally left out of this map and out of metadata.json.
#
# The app's Portuguese is Brazilian, so "pt" is pt-BR. pt-PT, es-MX and fr-CA are
# store-only: the app has one Portuguese, one Spanish and one French, but Portugal,
# Mexico (and most of Latin America) and French Canada each read a store page of
# their own, so metadata.json keeps text for them under their store codes.
LOCALE_MAP: dict[str, str] = {
    "en": "en-US",
    "ar": "ar-SA",
    "cs": "cs",
    "da": "da",
    "de": "de-DE",
    "es": "es-ES",
    "es-MX": "es-MX",
    "fi": "fi",
    "fr": "fr-FR",
    "fr-CA": "fr-CA",
    "he": "he",
    "hi": "hi",
    "id": "id",
    "it": "it",
    "ja": "ja",
    "ko": "ko",
    "nb": "no",
    "nl": "nl-NL",
    "pl": "pl",
    "pt": "pt-BR",
    "pt-PT": "pt-PT",
    "ru": "ru",
    "sv": "sv",
    "th": "th",
    "tr": "tr",
    "uk": "uk",
    "vi": "vi",
    "zh-Hans": "zh-Hans",
    "zh-Hant": "zh-Hant",
}

LANGUAGE_NAMES: dict[str, str] = {
    "ar": "Arabic",
    "cs": "Czech",
    "da": "Danish",
    "de": "German",
    "es": "Spanish (Spain)",
    "es-MX": "Spanish (Mexico)",
    "fi": "Finnish",
    "fr": "French (France)",
    "fr-CA": "French (Canada)",
    "he": "Hebrew",
    "hi": "Hindi",
    "id": "Indonesian",
    "it": "Italian",
    "ja": "Japanese",
    "ko": "Korean",
    "nb": "Norwegian Bokmål",
    "nl": "Dutch",
    "pl": "Polish",
    "pt": "Portuguese (Brazil)",
    "pt-PT": "Portuguese (Portugal)",
    "ru": "Russian",
    "sv": "Swedish",
    "th": "Thai",
    "tr": "Turkish",
    "uk": "Ukrainian",
    "vi": "Vietnamese",
    "zh-Hans": "Simplified Chinese",
    "zh-Hant": "Traditional Chinese",
}

# Map our JSON keys → App Store Connect attribute names.
VERSION_ATTR_MAP = {
    "whats_new": "whatsNew",
    "description": "description",
    "keywords": "keywords",
    "promotional_text": "promotionalText",
}
ACHIEVEMENT_ATTR_MAP = {
    "title": "name",  # NOTE: gameCenterAchievementLocalizations uses "name"
    "before_earned_description": "beforeEarnedDescription",
    "after_earned_description": "afterEarnedDescription",
}
APP_INFO_ATTR_MAP = {
    "name": "name",
    "subtitle": "subtitle",
}

# The locale whose links a locale new to the store takes.
PRIMARY_LOCALE = "en-US"
# A new version page is created only with these (from metadata.json or inherited);
# App Store Connect won't submit a page without them.
REQUIRED_NEW_VERSION_ATTRS = ("description", "keywords")
# Copied from en-US's live page onto a page being created.
VERSION_URL_ATTRS = ("supportUrl", "marketingUrl")
APP_INFO_URL_ATTRS = ("privacyPolicyUrl", "privacyChoicesUrl")
# What --fields may name.
FIELD_CHOICES = (*APP_INFO_ATTR_MAP, *VERSION_ATTR_MAP, "achievements")


# ---------- Translation via Claude ----------

def collect_missing(metadata: dict) -> list[tuple[list[str], str, str, int, str]]:
    """Walk metadata, return list of (path, english, tone, max_chars, locale) tuples
    for every locale that is null.

    A field whose 'en' is null is skipped whole: that's description, keywords,
    promotional_text and app_info's name and subtitle, whose nulls mean "keep the
    store's text" (see the module docstring). Only once 'en' is filled in, to
    replace the text everywhere, are its null locales translated."""
    out = []
    locales = [loc for loc in metadata["_meta"]["locales"] if loc != "en"]

    def walk(node: dict, path: list[str]) -> None:
        if "en" in node and isinstance(node["en"], str):
            english = node["en"]
            tone = node.get("_tone", "")
            max_chars = node.get("_max_chars", 4000)
            for loc in locales:
                if node.get(loc) is None:
                    out.append((path, english, tone, max_chars, loc))
            return
        for key, val in node.items():
            if key.startswith("_") or not isinstance(val, dict):
                continue
            walk(val, path + [key])

    walk(metadata.get("app_info", {}), ["app_info"])
    walk(metadata["version_localizations"], ["version_localizations"])
    walk(metadata["achievements"], ["achievements"])
    return out


def translate_field(client, english: str, tone: str, max_chars: int,
                    locales: list[str]) -> dict[str, str]:
    """Translate one English string into all given locales in a single Claude call."""
    schema = {
        "type": "object",
        "properties": {loc: {"type": "string"} for loc in locales},
        "required": locales,
        "additionalProperties": False,
    }
    locale_list = "\n".join(f"  - {loc}: {LANGUAGE_NAMES[loc]}" for loc in locales)
    system = (
        "You are a professional localizer for App Store and Game Center metadata. "
        "Translate the English text into each target locale.\n\n"
        f"CRITICAL CONSTRAINTS:\n"
        f"- Maximum {max_chars} characters per translation. Hard limit.\n"
        f"- Match the source tone, register, and formatting (line breaks, bullet "
        f"points, punctuation).\n"
        f"- Tone guidance: {tone}\n"
        "- Preserve the app name ('Hex Chess') unless the locale has a culturally "
        "established translation, and use standard chess terminology (checkmate, "
        "promotion, en passant, etc.) for the target language.\n"
        "- For keywords (comma-separated), translate each term and keep it comma-"
        "separated with no spaces after commas.\n"
        "- Do not add explanatory text. Return only the translation."
    )
    user = f"Source (English):\n{english}\n\nTarget locales:\n{locale_list}"
    response = client.messages.create(
        model="claude-opus-4-7",
        max_tokens=4096,
        system=system,
        messages=[{"role": "user", "content": user}],
        output_config={"format": {"type": "json_schema", "schema": schema}},
    )
    text = next(b.text for b in response.content if b.type == "text")
    return json.loads(text)


def fill_translations(metadata: dict) -> int:
    """Translate every missing locale via Claude. Returns number of translations made."""
    missing = collect_missing(metadata)
    if not missing:
        print("All translations already filled. Skipping Claude.")
        return 0

    try:
        import anthropic
    except ImportError:
        sys.exit("anthropic package not installed. pip install anthropic")

    client = anthropic.Anthropic()
    # Group by (english, tone, max_chars) so each unique source string is
    # translated in a single multi-locale call.
    groups: dict[tuple[str, str, int], list[tuple[list[str], str]]] = {}
    for path, english, tone, max_chars, loc in missing:
        groups.setdefault((english, tone, max_chars), []).append((path, loc))

    print(f"Translating {len(missing)} entries across {len(groups)} source strings...")
    count = 0
    for (english, tone, max_chars), entries in groups.items():
        locales = sorted({loc for _, loc in entries})
        preview = english.replace("\n", " ")[:60]
        print(f"  [{len(locales)} locales] {preview!r}")
        translations = translate_field(client, english, tone, max_chars, locales)
        for path, loc in entries:
            node = metadata
            for key in path:
                node = node[key]
            translation = translations[loc]
            if len(translation) > max_chars:
                print(f"    ⚠ {loc} exceeds {max_chars} chars ({len(translation)}), truncating")
                translation = translation[:max_chars]
            node[loc] = translation
            count += 1
    return count


# ---------- App Store Connect API ----------

def make_jwt() -> str:
    key_id = require_env("ASC_KEY_ID")
    issuer_id = require_env("ASC_ISSUER_ID")
    key_path = Path(require_env("ASC_KEY_PATH")).expanduser()
    if not key_path.exists():
        sys.exit(f"ASC_KEY_PATH does not exist: {key_path}")
    private_key = key_path.read_text()
    now = int(time.time())
    payload = {
        "iss": issuer_id,
        "iat": now,
        "exp": now + 20 * 60,  # max 20 minutes
        "aud": "appstoreconnect-v1",
    }
    return jwt.encode(payload, private_key, algorithm="ES256",
                      headers={"kid": key_id, "typ": "JWT"})


def require_env(name: str) -> str:
    val = os.environ.get(name)
    if not val:
        sys.exit(f"Missing required env var: {name}")
    return val


class ASCClient:
    # App Store Connect caps token lifetime at 20 minutes. A full achievement
    # upload (hundreds of localizations + image uploads) runs longer than that,
    # so refresh the token well before it expires rather than minting it once.
    TOKEN_TTL = 15 * 60  # seconds before we re-mint the JWT

    def __init__(self, dry_run: bool = False) -> None:
        self.dry_run = dry_run
        self.session = requests.Session()
        self._refresh_token()

    def _refresh_token(self) -> None:
        self.token = make_jwt()
        self.token_minted_at = time.time()
        self.headers = {
            "Authorization": f"Bearer {self.token}",
            "Content-Type": "application/json",
        }

    def _ensure_fresh_token(self) -> None:
        """Re-mint the JWT if it's close to App Store Connect's 20-minute limit."""
        if time.time() - self.token_minted_at >= self.TOKEN_TTL:
            self._refresh_token()

    def _send(self, method: str, url: str, label: str, *, params: dict | None = None,
              body: dict | None = None) -> requests.Response:
        """Issue a request, retrying transient 5xx/429 responses with backoff.

        App Store Connect intermittently returns 500 UNEXPECTED_ERROR and 429
        rate-limit responses that succeed on retry. Anything else is fatal.
        """
        max_attempts = 5
        for attempt in range(1, max_attempts + 1):
            self._ensure_fresh_token()
            r = self.session.request(method, url, headers=self.headers,
                                     params=params, json=body, timeout=60)
            if r.ok:
                return r
            if r.status_code in (429, 500, 502, 503, 504) and attempt < max_attempts:
                wait = 2 ** attempt  # 2, 4, 8, 16s
                print(f"    ⚠ {method} {label} -> {r.status_code}, retrying in {wait}s "
                      f"(attempt {attempt}/{max_attempts - 1})")
                time.sleep(wait)
                continue
            sys.exit(f"{method} {label} failed ({r.status_code}): {r.text}")
        # unreachable
        sys.exit(f"{method} {label} failed after {max_attempts} attempts")

    @staticmethod
    def _url(path: str) -> str:
        """A path is under /v1; a full URL (a /v2 endpoint, say) is taken as it is."""
        return path if path.startswith("http") else f"{ASC_BASE}/{path.lstrip('/')}"

    def get(self, url: str, params: dict | None = None) -> dict:
        url = self._url(url)
        return self._send("GET", url, url, params=params).json()

    def patch(self, path: str, body: dict) -> dict:
        url = self._url(path)
        if self.dry_run:
            print(f"    [dry-run] PATCH {path}")
            return {}
        return self._send("PATCH", url, path, body=body).json()

    def post(self, path: str, body: dict) -> dict:
        url = self._url(path)
        if self.dry_run:
            print(f"    [dry-run] POST {path}")
            return {"data": {"id": "dry-run-id"}}
        return self._send("POST", url, path, body=body).json()

    def delete(self, path: str) -> None:
        url = self._url(path)
        if self.dry_run:
            print(f"    [dry-run] DELETE {path}")
            return
        self._send("DELETE", url, path)


def _short(value: Any) -> str:
    text = " ".join(str(value).split())
    return repr(text if len(text) <= 60 else text[:59] + "…")


def report_changes(live: dict, attributes: dict) -> None:
    """Prints each attribute about to be written beside the text it replaces."""
    for key, value in attributes.items():
        before = _short(live[key]) if live.get(key) else "(none)"
        print(f"      {key}: {before} → {_short(value)}")


def check_written(answer: dict, attributes: dict, label: str) -> None:
    """Stops the run if App Store Connect's answer to a write doesn't hold what was sent."""
    stored = answer.get("data", {}).get("attributes")
    if stored is None:  # a dry run
        return
    wrong = [key for key, value in attributes.items() if stored.get(key) != value]
    if wrong:
        sys.exit(f"{label}: App Store Connect holds something else for {', '.join(wrong)}.")


def find_app_id(client: ASCClient, bundle_id: str) -> str:
    data = client.get("apps", params={"filter[bundleId]": bundle_id})["data"]
    if not data:
        sys.exit(f"No app found with bundle ID {bundle_id}")
    return data[0]["id"]


def find_editable_version(client: ASCClient, app_id: str,
                          version_string: str | None) -> str:
    """Find a version that's still editable (whatsNew etc. can be changed).

    iOS only: the app also has a Mac version (1.0, from 10 December 2026), whose page has no
    What's New and leaves out the iMessage app; this script writes the iPhone and iPad page."""
    editable_states = {
        "PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "METADATA_REJECTED",
        "REJECTED", "DEVELOPER_REJECTED", "INVALID_BINARY",
        "DEVELOPER_REMOVED_FROM_SALE", "REPLACED_WITH_NEW_VERSION",
    }
    data = client.get(f"apps/{app_id}/appStoreVersions",
                      params={"limit": 20, "filter[platform]": "IOS"})["data"]
    for v in data:
        attrs = v["attributes"]
        if version_string and attrs["versionString"] != version_string:
            continue
        if attrs["appStoreState"] in editable_states:
            print(f"  Using version {attrs['versionString']} (state: {attrs['appStoreState']})")
            return v["id"]
    sys.exit("No editable App Store version found. Create one in App Store Connect first.")


def find_previous_version_localizations(client: ASCClient, app_id: str,
                                        current_version_id: str) -> dict[str, dict]:
    """Return {asc_locale: {asc_attr: value}} from the most recent prior version
    that has localization data. Used to inherit description, keywords, etc."""
    data = client.get(f"apps/{app_id}/appStoreVersions",
                      params={"limit": 20, "filter[platform]": "IOS"})["data"]
    # Apple returns newest first, but be explicit
    versions = sorted(data, key=lambda v: v["attributes"].get("createdDate", ""), reverse=True)
    for v in versions:
        if v["id"] == current_version_id:
            continue
        locs = client.get(
            f"appStoreVersions/{v['id']}/appStoreVersionLocalizations",
            params={"limit": 50},
        )["data"]
        if not locs:
            continue
        print(f"  Inheriting from version {v['attributes']['versionString']} "
              f"(state: {v['attributes']['appStoreState']})")
        return {loc["attributes"]["locale"]: loc["attributes"] for loc in locs}
    print("  No prior version found — no inheritance available.")
    return {}


def upload_version_localizations(client: ASCClient, app_id: str, version_id: str,
                                 metadata: dict, whats_new_only: bool = False,
                                 skip_whats_new: bool = False,
                                 fields: set[str] | None = None) -> None:
    """PATCH whatsNew (from metadata.json) and inherit everything else
    (description, keywords, promotionalText) from the most recent prior version
    unless metadata.json explicitly overrides.

    A locale with no page on this version is created with its texts and with
    en-US's supportUrl and marketingUrl, but only if it has a description and
    keywords (see REQUIRED_NEW_VERSION_ATTRS).

    If whats_new_only is set, only the whatsNew field is considered — no
    inheritance lookup, no description/keywords/promotionalText pushes, and no
    new pages. If skip_whats_new is set, whatsNew is left as it is, while the app
    still changes before a release. If fields is given, only those keys of
    VERSION_ATTR_MAP are written; the others are neither written nor inherited."""
    existing = client.get(f"appStoreVersions/{version_id}/appStoreVersionLocalizations",
                          params={"limit": 50})["data"]
    by_locale = {loc["attributes"]["locale"]: loc["id"] for loc in existing}
    current_attrs = {loc["attributes"]["locale"]: loc["attributes"] for loc in existing}

    previous_attrs = {} if whats_new_only else \
        find_previous_version_localizations(client, app_id, version_id)
    primary_attrs = current_attrs.get(PRIMARY_LOCALE) or \
        previous_attrs.get(PRIMARY_LOCALE) or {}

    locales = [loc for loc in metadata["_meta"]["locales"]]
    vloc = metadata["version_localizations"]

    for xcode_loc in locales:
        asc_loc = LOCALE_MAP[xcode_loc]
        is_new = asc_loc not in by_locale
        if is_new and whats_new_only:
            print(f"  [{asc_loc}] new to the store: skipped, since --whats-new-only would "
                  f"make a page with nothing on it but What's New. Run without it to "
                  f"create the whole page.")
            continue
        attributes = {}
        sources: list[str] = []
        for json_key, asc_attr in VERSION_ATTR_MAP.items():
            if fields is not None and json_key not in fields:
                continue
            if whats_new_only and json_key != "whats_new":
                continue
            if skip_whats_new and json_key == "whats_new":
                continue
            override = vloc[json_key].get(xcode_loc)
            if override:
                # Skip if the live value is already identical — re-writing it is a
                # no-op edit that can trigger an App Store search re-index.
                if current_attrs.get(asc_loc, {}).get(asc_attr) == override:
                    continue
                attributes[asc_attr] = override
                sources.append(f"{asc_attr}=metadata")
            elif json_key == "whats_new":
                # Never inherit whatsNew — it's release-specific.
                continue
            else:
                inherited = previous_attrs.get(asc_loc, {}).get(asc_attr)
                # Only push if not already identical in the current version
                if inherited and current_attrs.get(asc_loc, {}).get(asc_attr) != inherited:
                    attributes[asc_attr] = inherited
                    sources.append(f"{asc_attr}=inherited")
        if is_new:
            missing = [a for a in REQUIRED_NEW_VERSION_ATTRS if not attributes.get(a)]
            if missing:
                print(f"  ⚠ [{asc_loc}] new to the store, but metadata.json has no "
                      f"{' or '.join(missing)} for '{xcode_loc}' and there's no earlier "
                      f"page to inherit from. Skipping rather than creating a page that "
                      f"can't be submitted.")
                continue
            for asc_attr in VERSION_URL_ATTRS:
                if primary_attrs.get(asc_attr):
                    attributes[asc_attr] = primary_attrs[asc_attr]
                    sources.append(f"{asc_attr}={PRIMARY_LOCALE}")
        if not attributes:
            continue

        if asc_loc in by_locale:
            loc_id = by_locale[asc_loc]
            print(f"  [{asc_loc}] updating: {', '.join(sources)}")
            report_changes(current_attrs[asc_loc], attributes)
            answer = client.patch(f"appStoreVersionLocalizations/{loc_id}", {
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "id": loc_id,
                    "attributes": attributes,
                }
            })
            check_written(answer, attributes, f"[{asc_loc}] version page")
        else:
            print(f"  [{asc_loc}] creating: {', '.join(sources)}")
            attributes["locale"] = asc_loc
            client.post("appStoreVersionLocalizations", {
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "attributes": attributes,
                    "relationships": {
                        "appStoreVersion": {
                            "data": {"type": "appStoreVersions", "id": version_id}
                        }
                    },
                }
            })


def find_editable_app_info(client: ASCClient, app_id: str) -> str | None:
    """The app info being prepared alongside an editable version, if any.

    An app has one app info per release: the live one, and one in
    PREPARE_FOR_SUBMISSION (or similar) once a new version exists. Only the latter
    takes a new name or subtitle."""
    editable_states = {
        "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED",
        "METADATA_REJECTED", "WAITING_FOR_REVIEW", "READY_FOR_REVIEW",
    }
    for info in client.get(f"apps/{app_id}/appInfos")["data"]:
        attrs = info["attributes"]
        states = {attrs.get("state"), attrs.get("appStoreState")}
        if states & editable_states:
            state = attrs.get("state") or attrs.get("appStoreState")
            print(f"  Using app info {info['id']} (state: {state})")
            return info["id"]
    return None


def upload_app_info_localizations(client: ASCClient, app_id: str, metadata: dict,
                                  fields: set[str] | None = None) -> None:
    """Write app_info's name and subtitle to the editable app info's localizations.

    A value is written only where it differs from the live one; a null keeps the
    live text. A locale with no localization yet is created with its name and
    subtitle and with en-US's privacy policy URL; one without a name is skipped
    with a warning, as App Store Connect won't create it. If fields is given, only
    those keys of APP_INFO_ATTR_MAP are written."""
    info_id = find_editable_app_info(client, app_id)
    if not info_id:
        print("  ⚠ No editable app info (name, subtitle) found. Create a new App Store "
              "version in App Store Connect first. Skipping.")
        return

    existing = client.get(f"appInfos/{info_id}/appInfoLocalizations",
                          params={"limit": 50})["data"]
    by_locale = {loc["attributes"]["locale"]: loc["id"] for loc in existing}
    current_attrs = {loc["attributes"]["locale"]: loc["attributes"] for loc in existing}
    primary_attrs = current_attrs.get(PRIMARY_LOCALE, {})
    section = metadata.get("app_info", {})

    for xcode_loc in metadata["_meta"]["locales"]:
        asc_loc = LOCALE_MAP[xcode_loc]
        live = current_attrs.get(asc_loc, {})
        attributes = {}
        sources: list[str] = []
        for json_key, asc_attr in APP_INFO_ATTR_MAP.items():
            if fields is not None and json_key not in fields:
                continue
            value = section.get(json_key, {}).get(xcode_loc)
            if value and live.get(asc_attr) != value:
                attributes[asc_attr] = value
                sources.append(f"{asc_attr}=metadata")

        if asc_loc in by_locale:
            if not attributes:
                continue
            loc_id = by_locale[asc_loc]
            print(f"  [{asc_loc}] updating: {', '.join(sources)}")
            report_changes(live, attributes)
            answer = client.patch(f"appInfoLocalizations/{loc_id}", {
                "data": {
                    "type": "appInfoLocalizations",
                    "id": loc_id,
                    "attributes": attributes,
                }
            })
            check_written(answer, attributes, f"[{asc_loc}] name and subtitle")
            continue

        if not attributes.get("name"):
            print(f"  ⚠ [{asc_loc}] new to the store, but metadata.json's app_info has no "
                  f"name for '{xcode_loc}'. Skipping.")
            continue
        for asc_attr in APP_INFO_URL_ATTRS:
            if primary_attrs.get(asc_attr):
                attributes[asc_attr] = primary_attrs[asc_attr]
                sources.append(f"{asc_attr}={PRIMARY_LOCALE}")
        print(f"  [{asc_loc}] creating: {', '.join(sources)}")
        attributes["locale"] = asc_loc
        client.post("appInfoLocalizations", {
            "data": {
                "type": "appInfoLocalizations",
                "attributes": attributes,
                "relationships": {
                    "appInfo": {"data": {"type": "appInfos", "id": info_id}}
                },
            }
        })


def resolve_image_path(image_field: str | None) -> Path | None:
    """Resolve an _default_image path relative to scripts/. None if missing."""
    if not image_field:
        return None
    path = Path(image_field).expanduser()
    if not path.is_absolute():
        path = SCRIPT_DIR / path
    if not path.exists():
        sys.exit(f"Image file not found: {path}")
    return path


def _image_is_complete(img: dict) -> bool:
    """True if a gameCenterAchievementImage finished uploading and processing.

    A reserved-but-unfinished image (bytes PUT but the final 'uploaded' PATCH
    never landed) reports uploaded=False / an incomplete assetDeliveryState and
    has no rendered imageAsset. Treat anything not fully COMPLETE as incomplete
    so the caller can replace it.
    """
    attrs = img.get("attributes", {})
    if attrs.get("uploaded") is False:
        return False
    state = (attrs.get("assetDeliveryState") or {}).get("state")
    if state and state != "COMPLETE":
        return False
    return True


def upload_achievement_image(client: ASCClient, loc_id: str, image_path: Path) -> None:
    """Upload an image and attach it to a gameCenterAchievementLocalization."""
    if client.dry_run:
        print(f"    [dry-run] upload image {image_path.name}")
        return

    image_bytes = image_path.read_bytes()
    # 1. Reserve an upload slot
    resp = client.post("gameCenterAchievementImages", {
        "data": {
            "type": "gameCenterAchievementImages",
            "attributes": {
                "fileSize": len(image_bytes),
                "fileName": image_path.name,
            },
            "relationships": {
                "gameCenterAchievementLocalization": {
                    "data": {
                        "type": "gameCenterAchievementLocalizations",
                        "id": loc_id,
                    }
                }
            },
        }
    })
    img_id = resp["data"]["id"]
    upload_operations = resp["data"]["attributes"]["uploadOperations"]

    # 2. PUT bytes to each upload operation
    for op in upload_operations:
        headers = {h["name"]: h["value"] for h in op["requestHeaders"]}
        chunk = image_bytes[op["offset"]:op["offset"] + op["length"]]
        for attempt in range(1, 5):
            r = requests.put(op["url"], headers=headers, data=chunk, timeout=120)
            if r.ok:
                break
            if r.status_code in (429, 500, 502, 503, 504) and attempt < 4:
                wait = 2 ** attempt
                print(f"    ⚠ image PUT -> {r.status_code}, retrying in {wait}s")
                time.sleep(wait)
                continue
            sys.exit(f"Image upload PUT failed ({r.status_code}): {r.text}")

    # 3. Mark as uploaded
    client.patch(f"gameCenterAchievementImages/{img_id}", {
        "data": {
            "type": "gameCenterAchievementImages",
            "id": img_id,
            "attributes": {"uploaded": True},
        }
    })


def upload_achievements(client: ASCClient, app_id: str, metadata: dict) -> None:
    """Update Game Center achievement localizations."""
    detail = client.get(f"apps/{app_id}/gameCenterDetail")["data"]
    detail_id = detail["id"]

    achievements_resp = client.get(
        f"gameCenterDetails/{detail_id}/gameCenterAchievements",
        params={"limit": 200},
    )
    achievements_by_ref = {a["attributes"]["referenceName"]: a for a in achievements_resp["data"]}
    achievements_by_vendor = {a["attributes"]["vendorIdentifier"]: a for a in achievements_resp["data"]}

    for ach_id, ach_meta in metadata["achievements"].items():
        ach = achievements_by_vendor.get(ach_id) or achievements_by_ref.get(ach_id)
        if not ach:
            print(f"  ⚠ Achievement '{ach_id}' not found in App Store Connect. "
                  f"Create it first (under Game Center > Achievements).")
            continue
        ach_apple_id = ach["id"]
        image_path = resolve_image_path(ach_meta.get("_default_image"))
        print(f"\nAchievement: {ach_id}")

        existing = client.get(
            f"gameCenterAchievements/{ach_apple_id}/localizations",
            params={"limit": 50},
        )["data"]
        by_locale = {loc["attributes"]["locale"]: loc["id"] for loc in existing}
        live_attrs = {loc["attributes"]["locale"]: loc["attributes"] for loc in existing}

        for xcode_loc in metadata["_meta"]["locales"]:
            asc_loc = LOCALE_MAP[xcode_loc]
            attributes = {}
            for json_key, asc_attr in ACHIEVEMENT_ATTR_MAP.items():
                val = ach_meta[json_key].get(xcode_loc)
                if val:
                    attributes[asc_attr] = val
            if not attributes:
                continue

            if asc_loc in by_locale:
                loc_id = by_locale[asc_loc]
                # Write only what differs from the live text, as for the version.
                changed = {k: v for k, v in attributes.items()
                           if live_attrs[asc_loc].get(k) != v}
                if changed:
                    print(f"  [{asc_loc}] updating: {', '.join(changed)}")
                    report_changes(live_attrs[asc_loc], changed)
                    answer = client.patch(f"gameCenterAchievementLocalizations/{loc_id}", {
                        "data": {
                            "type": "gameCenterAchievementLocalizations",
                            "id": loc_id,
                            "attributes": changed,
                        }
                    })
                    check_written(answer, changed, f"[{asc_loc}] {ach_id}")
                # Self-heal: a localization created on a prior run may be missing
                # its image, or have an image that was reserved but never finished
                # uploading (e.g. the token expired before the final "uploaded"
                # PATCH). Attach the default image if none is present; replace it
                # if it's stuck in an incomplete state.
                if image_path and not client.dry_run:
                    img = client.get(
                        f"gameCenterAchievementLocalizations/{loc_id}/gameCenterAchievementImage"
                    ).get("data")
                    if img and not _image_is_complete(img):
                        print(f"  [{asc_loc}] image incomplete, replacing {image_path.name}")
                        client.delete(f"gameCenterAchievementImages/{img['id']}")
                        img = None
                    if not img:
                        print(f"  [{asc_loc}] no image present, uploading {image_path.name}")
                        upload_achievement_image(client, loc_id, image_path)
            else:
                if not image_path:
                    print(f"  [{asc_loc}] missing and no _default_image set for "
                          f"'{ach_id}'. Add an image path to metadata.json or create "
                          f"this locale manually in App Store Connect. Skipping.")
                    continue
                print(f"  [{asc_loc}] creating with image {image_path.name}")
                attributes["locale"] = asc_loc
                resp = client.post("gameCenterAchievementLocalizations", {
                    "data": {
                        "type": "gameCenterAchievementLocalizations",
                        "attributes": attributes,
                        "relationships": {
                            "gameCenterAchievement": {
                                "data": {
                                    "type": "gameCenterAchievements",
                                    "id": ach_apple_id,
                                }
                            }
                        },
                    }
                })
                new_loc_id = resp["data"]["id"]
                upload_achievement_image(client, new_loc_id, image_path)


# ---------- Main ----------

def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--translate", action="store_true",
                        help="Auto-fill missing locales via Claude API before uploading.")
    parser.add_argument("--translate-only", action="store_true",
                        help="Auto-fill missing locales via Claude API and exit (no upload).")
    parser.add_argument("--dry-run", action="store_true",
                        help="Print upload calls without making them.")
    parser.add_argument("--version", help="Target a specific App Store version string.")
    parser.add_argument("--skip-version", action="store_true",
                        help="Skip the App Store page: version texts, name and subtitle "
                             "(only do Game Center).")
    parser.add_argument("--skip-achievements", action="store_true",
                        help="Skip Game Center achievements (only do the App Store page).")
    parser.add_argument("--whats-new-only", action="store_true",
                        help="Push only the whatsNew field, to pages that exist (no "
                             "inherited description/keywords/promotional_text, no name "
                             "or subtitle, no new locales, no Game Center achievements).")
    parser.add_argument("--skip-whats-new", action="store_true",
                        help="Push everything but the whatsNew field, which is left as it "
                             "is (new pages are created without it).")
    parser.add_argument("--only", metavar="LOCALES",
                        help="Write only these locales, comma-separated, as metadata.json or "
                             "App Store Connect names them (es or es-ES). The others are left "
                             "as they are.")
    parser.add_argument("--fields", metavar="FIELDS",
                        help="Write only these fields, comma-separated: "
                             + ", ".join(FIELD_CHOICES) + ". The others are left as they "
                             "are, and nothing is inherited for them.")
    args = parser.parse_args()
    if args.whats_new_only and args.skip_whats_new:
        parser.error("--whats-new-only and --skip-whats-new contradict each other.")
    if args.fields and (args.whats_new_only or args.skip_whats_new):
        parser.error("--fields says which fields to write: leave out --whats-new-only and "
                     "--skip-whats-new.")
    if (args.only or args.fields) and (args.translate or args.translate_only):
        parser.error("Translate first, then upload with --only or --fields.")
    fields = None
    if args.fields:
        fields = {name.strip() for name in args.fields.split(",") if name.strip()}
        if unknown := sorted(fields - set(FIELD_CHOICES)):
            parser.error(f"--fields: there is no {', '.join(unknown)}. "
                         f"Choose from {', '.join(FIELD_CHOICES)}.")

    load_config()
    metadata = json.loads(METADATA_PATH.read_text())

    if args.only:
        locales = metadata["_meta"]["locales"]
        by_store = {LOCALE_MAP[key]: key for key in locales}
        chosen = set()
        for name in (n.strip() for n in args.only.split(",") if n.strip()):
            key = name if name in locales else by_store.get(name)
            if not key:
                parser.error(f"--only: metadata.json has no locale {name}.")
            chosen.add(key)
        # Every upload below goes through _meta.locales. The file itself is not written.
        metadata["_meta"]["locales"] = [key for key in locales if key in chosen]
        print("Only " + ", ".join(LOCALE_MAP[key] for key in metadata["_meta"]["locales"]))
    if fields is not None:
        print("Only " + ", ".join(sorted(fields)))

    if args.translate or args.translate_only:
        n = fill_translations(metadata)
        if n:
            METADATA_PATH.write_text(json.dumps(metadata, indent=2, ensure_ascii=False) + "\n")
            print(f"Wrote {n} translations back to {METADATA_PATH.name}")

    if args.translate_only:
        return

    client = ASCClient(dry_run=args.dry_run)
    bundle_id = metadata["_meta"]["bundle_id"]
    print(f"\nLooking up app {bundle_id}...")
    app_id = find_app_id(client, bundle_id)

    version_fields = None if fields is None else fields & set(VERSION_ATTR_MAP)
    app_info_fields = None if fields is None else fields & set(APP_INFO_ATTR_MAP)

    if not args.skip_version and version_fields != set():
        print("\n=== App Store version localizations ===")
        version_id = find_editable_version(client, app_id, args.version)
        upload_version_localizations(client, app_id, version_id, metadata,
                                     whats_new_only=args.whats_new_only,
                                     skip_whats_new=args.skip_whats_new,
                                     fields=version_fields)

    if not args.skip_version and not args.whats_new_only and app_info_fields != set():
        print("\n=== App info localizations (name, subtitle) ===")
        upload_app_info_localizations(client, app_id, metadata, fields=app_info_fields)

    if not args.skip_achievements and not args.whats_new_only and \
            (fields is None or "achievements" in fields):
        print("\n=== Game Center achievements ===")
        upload_achievements(client, app_id, metadata)

    print("\nDone.")


if __name__ == "__main__":
    main()
