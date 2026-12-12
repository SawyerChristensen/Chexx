#!/usr/bin/env python3
"""Create the Game Center achievements that App Store Connect does not have yet, and keep them
in line with scripts/metadata.json and the badges.

For each achievement in the app (AchievementID.swift, in its order) that App Store Connect lacks,
this makes the achievement (its points and whether it is secret, from NEW below), its first
version, a localization in every language scripts/metadata.json has all three texts for, and on
each localization its badge, ~/HexChessCollection/Achievement Icons/PNG/<Game Center id>.png,
where one is drawn.

Run again, it makes nothing twice. On an achievement whose newest version has not gone to review,
it brings that version in line: it adds a language translated since, changes a text that
metadata.json now words otherwise, and puts on the badge where a localization has none, a stuck
one, or another than the one drawn (by file name and size). An achievement in review is left
alone. A live one is only reported, unless --new-versions is given: then it makes the
achievement's next version, which starts as a copy of the live one, and brings that in line. The
new version goes to review with the next app version it is added to.

It uses the v2 endpoints (achievement, version, localization, image). upload_metadata.py's v1
endpoints for achievements are deprecated since App Store Connect API 4.3, and cannot make a
version.

Usage:
    python create_achievements.py --dry-run          # GET only: print what it would do
    python create_achievements.py --only Hexathon    # one achievement
    python create_achievements.py                    # every one missing or not yet in review
    python create_achievements.py --new-versions     # and a new version of every live one behind

Credentials as for upload_metadata.py (~/.appstoreconnect/config.env).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import time
from pathlib import Path

import requests

import upload_metadata as um

V2 = "https://api.appstoreconnect.apple.com/v2/"
REPO = um.SCRIPT_DIR.parent
BADGES = Path("~/HexChessCollection/Achievement Icons/PNG").expanduser()
GAME_CENTER_LIMIT = 1000

# The 16 achievements 2.0 adds: (points, secret). The points are TO DO.md's proposals of
# 8 December 2026, with Seasoned Hexpert and Hextraordinary raised on 11 December: 930 of Game
# Center's 1,000 with the nine already live (Hexclusion Zone, 50, was made too, and deleted on
# 9 December 2026, the app no longer having it; Hexplorer, 50, is in App Store Connect but out
# of 2.0, kept for a later version). Once an achievement is
# in App Store Connect, App Store Connect holds its points, and this is not read for it again.
NEW: dict[str, tuple[int, bool]] = {
    "TacticalHexcellence": (40, False),
    "UnHexcitingFinish": (30, True),
    "HexceptionalMorale": (40, False),
    "TheGreatHexcape": (40, False),
    "HexpectTheUnexpected": (10, True),
    "Hexhausted": (30, True),
    "Hexathon": (50, False),
    "Hexperimenter": (50, False),
    "HexcuseMe": (10, False),
    "Hexcommunicated": (25, False),
    "Hexodus": (30, False),
    "HexistentialCrisis": (10, True),
    "CloseHexcounters": (15, False),
    "SixthSense": (25, False),
    "Hextraordinary": (80, False),
    "SeasonedHexpert": (100, True),
}

# A version in one of these states takes new localizations and badges.
EDITABLE = {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "REJECTED", "DEVELOPER_REJECTED"}

# metadata.json's field -> App Store Connect's attribute.
TEXTS = {"title": "name",
         "before_earned_description": "beforeEarnedDescription",
         "after_earned_description": "afterEarnedDescription"}


def app_order() -> list[str]:
    swift = (REPO / "HexChess/Features/Achievements/AchievementID.swift").read_text()
    return re.findall(r'case \.\w+:\s+return "(\w+)"', swift)


def texts_for(meta: dict, gc: str) -> dict[str, dict[str, str]]:
    """App Store Connect locale -> the three texts, for every language that has all three."""
    entry = meta["achievements"][gc]
    out = {}
    for code in meta["_meta"]["locales"]:
        attrs = {attr: entry[field].get(code) for field, attr in TEXTS.items()}
        if all(attrs.values()):
            out[um.LOCALE_MAP[code]] = attrs
    return out


def newest_version(client: um.ASCClient, achievement_id: str) -> dict:
    versions = client.get(f"{V2}gameCenterAchievements/{achievement_id}/versions",
                          params={"limit": 200})["data"]
    return max(versions, key=lambda v: v["attributes"]["version"])


def create_achievement(client: um.ASCClient, detail_id: str, gc: str, name: str) -> str:
    points, secret = NEW[gc]
    resp = client.post(f"{V2}gameCenterAchievements", {
        "data": {
            "type": "gameCenterAchievements",
            "attributes": {"referenceName": name, "vendorIdentifier": gc, "points": points,
                           "showBeforeEarned": not secret, "repeatable": False},
            "relationships": {
                "gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": detail_id}},
                "versions": {"data": [{"type": "gameCenterAchievementVersions",
                                       "id": "${version}"}]},
            },
        },
        "included": [{"type": "gameCenterAchievementVersions", "id": "${version}"}],
    })
    return resp["data"]["id"]


def upload_badge(client: um.ASCClient, localization_id: str, badge: Path) -> None:
    """Reserve the image, send its bytes, then mark it uploaded."""
    data = badge.read_bytes()
    resp = client.post(f"{V2}gameCenterAchievementImages", {
        "data": {
            "type": "gameCenterAchievementImages",
            "attributes": {"fileName": badge.name, "fileSize": len(data)},
            "relationships": {"localization": {"data": {
                "type": "gameCenterAchievementLocalizations", "id": localization_id}}},
        }
    })["data"]
    for op in resp["attributes"]["uploadOperations"]:
        headers = {h["name"]: h["value"] for h in op["requestHeaders"]}
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        for attempt in range(1, 5):
            r = requests.request(op.get("method", "PUT"), op["url"], headers=headers,
                                 data=chunk, timeout=120)
            if r.ok:
                break
            if r.status_code in (429, 500, 502, 503, 504) and attempt < 4:
                time.sleep(2 ** attempt)
                continue
            sys.exit(f"Badge upload failed ({r.status_code}): {r.text}")
    client.patch(f"{V2}gameCenterAchievementImages/{resp['id']}", {
        "data": {"type": "gameCenterAchievementImages", "id": resp["id"],
                 "attributes": {"uploaded": True}}
    })


def image_is_stuck(image: dict) -> bool:
    """Reserved but never finished (no bytes, or no final PATCH), or refused by Apple."""
    attrs = image.get("attributes", {})
    state = (attrs.get("assetDeliveryState") or {}).get("state")
    return state in ("AWAITING_UPLOAD", "FAILED")


def badge_is_current(image: dict, badge: Path) -> bool:
    """The image is the drawn badge, finished: same file name and size, and not stuck."""
    attrs = image.get("attributes", {})
    return (not image_is_stuck(image) and attrs.get("fileName") == badge.name
            and attrs.get("fileSize") == badge.stat().st_size)


def new_version(client: um.ASCClient, achievement_id: str) -> dict:
    """The achievement's next version, a copy of the live one's languages, texts and badges."""
    return client.post(f"{V2}gameCenterAchievementVersions", {"data": {
        "type": "gameCenterAchievementVersions",
        "relationships": {"achievement": {"data": {
            "type": "gameCenterAchievements", "id": achievement_id}}},
    }})["data"]


def sync_version(client: um.ASCClient, version_id: str, wanted: dict[str, dict[str, str]],
                 badge: Path | None, dry_run: bool) -> tuple[dict[str, int], list[str]]:
    """Bring a version in line: add the missing localizations, change the texts that differ, and
    put on the drawn badge where it is missing or another. Returns how many of each it changed,
    and a line for each text; in a dry run it only counts them."""
    resp = client.get(f"{V2}gameCenterAchievementVersions/{version_id}/localizations",
                      params={"include": "image", "limit": 200})
    images = {i["id"]: i for i in resp.get("included", [])
              if i["type"] == "gameCenterAchievementImages"}
    have = {}
    for loc in resp["data"]:
        image_ref = ((loc.get("relationships") or {}).get("image") or {}).get("data")
        have[loc["attributes"]["locale"]] = (loc, images.get(image_ref["id"]) if image_ref else None)

    made = {"languages": 0, "texts": 0, "badges": 0}
    notes = []
    for locale, attrs in wanted.items():
        if locale in have:
            loc, image = have[locale]
            loc_id = loc["id"]
            changed = {k: v for k, v in attrs.items() if loc["attributes"].get(k) != v}
            if changed:
                notes.append(f"[{locale}] {', '.join(changed)}"
                             + (f": {changed['name']}" if "name" in changed else ""))
                if not dry_run:
                    client.patch(f"{V2}gameCenterAchievementLocalizations/{loc_id}", {
                        "data": {"type": "gameCenterAchievementLocalizations", "id": loc_id,
                                 "attributes": changed}})
                made["texts"] += 1
        elif dry_run:
            loc_id, image = None, None
            made["languages"] += 1
        else:
            loc_id = client.post(f"{V2}gameCenterAchievementLocalizations", {
                "data": {
                    "type": "gameCenterAchievementLocalizations",
                    "attributes": {"locale": locale, **attrs},
                    "relationships": {"version": {"data": {
                        "type": "gameCenterAchievementVersions", "id": version_id}}},
                }
            })["data"]["id"]
            image = None
            made["languages"] += 1
        if badge is None:
            continue
        if image and not badge_is_current(image, badge):
            if not dry_run:
                client.delete(f"{V2}gameCenterAchievementImages/{image['id']}")
            image = None
        if image is None:
            if not dry_run:
                upload_badge(client, loc_id, badge)
            made["badges"] += 1
    return made, notes


def describe(made: dict[str, int]) -> str:
    return ", ".join(f"{n} {what if n != 1 else what[:-1]}"
                     for what, n in made.items() if n) or "nothing"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dry-run", action="store_true",
                        help="GET only: print what would be done.")
    parser.add_argument("--new-versions", action="store_true",
                        help="Make a new version of each live achievement that is behind.")
    parser.add_argument("--only", metavar="ID", action="append",
                        help="Only this Game Center id (may be given more than once).")
    args = parser.parse_args()

    um.load_config()
    meta = json.loads(um.METADATA_PATH.read_text())
    order = app_order()
    unknown = [gc for gc in args.only or [] if gc not in order]
    if unknown:
        sys.exit(f"Not an achievement in AchievementID.swift: {', '.join(unknown)}")

    client = um.ASCClient(dry_run=args.dry_run)
    app_id = um.find_app_id(client, meta["_meta"]["bundle_id"])
    detail_id = client.get(f"apps/{app_id}/gameCenterDetail")["data"]["id"]
    listed = client.get(f"gameCenterDetails/{detail_id}/gameCenterAchievementsV2",
                        params={"limit": 200})["data"]
    on_store = {a["attributes"]["vendorIdentifier"]: a for a in listed}

    missing = [gc for gc in order if gc not in on_store]
    no_points = [gc for gc in missing if gc not in NEW]
    if no_points:
        sys.exit(f"No points chosen for {', '.join(no_points)}: add them to NEW.")
    total = (sum(a["attributes"]["points"] for a in listed if not a["attributes"]["archived"])
             + sum(NEW[gc][0] for gc in missing))
    if total > GAME_CENTER_LIMIT:
        sys.exit(f"{total} points in all, over Game Center's {GAME_CENTER_LIMIT}.")
    print(f"{len(on_store)} achievements in App Store Connect, {len(missing)} to create; "
          f"{total} points in all once they are.")

    for gc in args.only or order:
        wanted = texts_for(meta, gc)
        badge = BADGES / f"{gc}.png"
        badge = badge if badge.exists() else None
        if "en-US" not in wanted:
            sys.exit(f"{gc}: metadata.json has no English texts.")
        name = wanted["en-US"]["name"]

        if gc in on_store:
            version = newest_version(client, on_store[gc]["id"])
            state = version["attributes"]["state"]
            if state != "LIVE" and state not in EDITABLE:
                continue
            behind, notes = sync_version(client, version["id"], wanted, badge, dry_run=True)
            if not any(behind.values()):
                continue
            number = version["attributes"]["version"]
            if state != "LIVE":
                print(f"\n{gc}: version {number}, {state}, behind")
            elif not args.new_versions:
                print(f"\n{gc}: live, and behind ({describe(behind)}); "
                      f"--new-versions makes a version to catch it up")
                continue
            else:
                print(f"\n{gc}: live, {'would make' if args.dry_run else 'making'} "
                      f"version {number + 1}")
                if not args.dry_run:
                    version = new_version(client, on_store[gc]["id"])
        else:
            points, secret = NEW[gc]
            print(f"\n{gc}: creating, {points} points{', secret' if secret else ''}, "
                  f"{len(wanted)} language{'s' if len(wanted) != 1 else ''}, {'a badge' if badge else 'no badge yet'}")
            if args.dry_run:
                continue
            achievement_id = create_achievement(client, detail_id, gc, name)
            version = newest_version(client, achievement_id)

        made, notes = sync_version(client, version["id"], wanted, badge, args.dry_run)
        for note in notes:
            print(f"    {note}")
        print(f"  {gc}: {describe(made)} {'would change' if args.dry_run else 'changed'}")

    print("\nDone." if not args.dry_run else "\nDry run: nothing was sent.")


if __name__ == "__main__":
    main()
