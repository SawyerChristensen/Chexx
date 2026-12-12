#!/usr/bin/env python3
"""Turns the iOS app's art, sounds and translations into the Android app's assets.

The iOS project stays the one place any of it is edited: Gradle runs this before every build
(`importAppleResources` in app/build.gradle.kts) and the app reads what it writes from
`assets/apple/` (AppleImages.kt, Localization.kt, SoundManager.kt).

    import_apple_resources.py --out DIR --repo REPO_ROOT
    import_apple_resources.py --res-out DIR --repo REPO_ROOT

With --out, writes, under DIR/apple:
    images/<name>.<png|jpg>            every image set, by the name the Swift asks for it by
    images/<locale>/<name>.<png|jpg>   an image set's localized variants
    images.json                        {"names": {name: file}, "localized": {name: {locale: file}}}
    colors.json                        {name: [r, g, b, a]}  every color set, sRGB 0…1
    symbols.json                       {name: {width, top, bottom, paths: [{d, level}]}}  each
                                       custom symbol (.symbolset) named in OWN_SYMBOLS, its
                                       Regular-S glyph (Platform/Symbols.kt's CustomSymbols)
    sounds/<name>.<m4a|wav|mp3>        every sound; .caf is rewritten as 16-bit .wav (afconvert)
    strings/<language>.json            the string catalogs, one file a language (see Localization.kt)
    strings/languages.json             the languages there are
    files/<name>                       files read whole (the daily puzzles)

With --res-out, writes, under DIR (a generated resources directory, `importNotificationSound`):
    raw/<name>.wav                     the notifications' sound, which a notification channel can
                                       only be given as a resource (RefillNotifier.kt)
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ElementTree

# The catalogs the app draws from, first wins where two hold the same name.
IMAGE_CATALOGS = [
    "HexChessKit/UI/Resources/Pieces.xcassets",
    "HexChess/Resources/Assets.xcassets",
]
SOUND_FOLDERS = [
    "HexChessKit/UI/Resources/Sounds",
    "HexChess/Resources/NotificationSounds",
    "HexChess/Resources/Music",
]
# The app's own catalog, then the extension's for anything a shared file asks for that only it has,
# then Info.plist's: the reasons iOS shows when it asks for a permission, which Android has the app
# say itself (Bluetooth's, NearbyMesh.kt).
STRING_CATALOGS = [
    "HexChess/Resources/Localizable.xcstrings",
    "HexChessKit/UI/Resources/Localizable.xcstrings",
    "HexChess/Resources/InfoPlist.xcstrings",
]
# Files the app reads whole, as the iOS app's bundle has them: copied to files/<name>.
FILES = [
    "HexChess/Features/Puzzles/DailyPuzzles.json",
    "HexChess/Features/Profile/Countries.json",
]
# Sounds a notification channel plays, which have to be resources: by resource name (lower-case
# letters, digits and underscores), as RefillNotifier.kt asks for them (`R.raw.<name>`).
NOTIFICATION_SOUNDS = {
    "notification_move": "HexChess/Resources/NotificationSounds/notification_move.caf",
    "notification_win": "HexChess/Resources/NotificationSounds/notification_win.caf",
}
IMAGE_TYPES = {".png", ".jpg", ".jpeg"}
SOUND_TYPES = {".m4a", ".mp3", ".wav", ".caf"}


def fresh(path):
    shutil.rmtree(path, ignore_errors=True)
    os.makedirs(path)


# MARK: Images and colours

def is_dark(entry):
    """Whether an image set's entry is its dark mode picture (`luminosity: dark`)."""
    return any(a.get("appearance") == "luminosity" and a.get("value") == "dark" for a in entry.get("appearances", []))


def sharpest(entries):
    """The sharpest file there is among an image set's entries: a few sets carry 1x, 2x and 3x."""
    order = {"3x": 3, "2x": 2, "1x": 1}
    entries = sorted(entries, key=lambda i: (order.get(i.get("scale"), 0), i.get("idiom") == "iphone"), reverse=True)
    return entries[0]["filename"] if entries else None


def pick_image(images):
    """The file an image set is drawn from, its dark mode picture if it has one, and its
    localized variants."""
    files = [i for i in images if "filename" in i and "locale" not in i]
    plain = [i for i in files if not i.get("appearances")]
    dark = [i for i in files if is_dark(i)]
    localized = {i["locale"]: i["filename"] for i in images if "filename" in i and "locale" in i}
    return sharpest(plain), sharpest(dark), localized


def import_images(repo, out):
    images_dir = os.path.join(out, "images")
    fresh(images_dir)
    names, dark_names, localized_names, colors = {}, {}, {}, {}
    for catalog in IMAGE_CATALOGS:
        root = os.path.join(repo, catalog)
        for folder, _, files in os.walk(root):
            if "Contents.json" not in files:
                continue
            name, kind = os.path.splitext(os.path.basename(folder))
            if kind == ".imageset":
                if name in names:
                    continue
                with open(os.path.join(folder, "Contents.json")) as f:
                    contents = json.load(f)
                filename, dark, localized = pick_image(contents.get("images", []))
                if not filename or os.path.splitext(filename)[1].lower() not in IMAGE_TYPES:
                    continue
                target = name + os.path.splitext(filename)[1].lower()
                shutil.copyfile(os.path.join(folder, filename), os.path.join(images_dir, target))
                names[name] = target
                # The picture shown in dark mode, where the set has one (the menu's king, which
                # gains a white outline there): `AppleImages.named(name, dark = true)`.
                if dark and os.path.splitext(dark)[1].lower() in IMAGE_TYPES:
                    os.makedirs(os.path.join(images_dir, "dark"), exist_ok=True)
                    dark_target = name + os.path.splitext(dark)[1].lower()
                    shutil.copyfile(os.path.join(folder, dark), os.path.join(images_dir, "dark", dark_target))
                    dark_names[name] = f"dark/{dark_target}"
                for locale, file in localized.items():
                    if os.path.splitext(file)[1].lower() not in IMAGE_TYPES:
                        continue
                    os.makedirs(os.path.join(images_dir, locale), exist_ok=True)
                    local_target = name + os.path.splitext(file)[1].lower()
                    shutil.copyfile(os.path.join(folder, file), os.path.join(images_dir, locale, local_target))
                    localized_names.setdefault(name, {})[locale] = f"{locale}/{local_target}"
            elif kind == ".colorset":
                if name in colors:
                    continue
                with open(os.path.join(folder, "Contents.json")) as f:
                    contents = json.load(f)
                for entry in contents.get("colors", []):
                    if entry.get("appearances"):
                        continue  # The app is drawn dark-on-dark from one palette; the plain entry is it.
                    components = entry.get("color", {}).get("components")
                    if components:
                        colors[name] = [component(components.get(k, "1")) for k in ("red", "green", "blue", "alpha")]
    with open(os.path.join(out, "images.json"), "w") as f:
        json.dump({"names": names, "dark": dark_names, "localized": localized_names}, f, sort_keys=True, separators=(",", ":"))
    with open(os.path.join(out, "colors.json"), "w") as f:
        json.dump(colors, f, sort_keys=True, separators=(",", ":"))
    return len(names)


# MARK: Custom symbols

SVG = "{http://www.w3.org/2000/svg}"
# How many of a path command's numbers each step takes, and which of them are x (0) and y (1)
# coordinates; None for a number that isn't one (an arc's radii, angle and flags).
PATH_STEPS = {
    "M": (0, 1), "L": (0, 1), "T": (0, 1), "H": (0,), "V": (1,),
    "C": (0, 1, 0, 1, 0, 1), "S": (0, 1, 0, 1), "Q": (0, 1, 0, 1),
    "A": (None, None, None, None, None, 0, 1), "Z": (),
}
PATH_TOKENS = re.compile(r"[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")
# A path's hierarchical layer, as the symbol's template names it: "hierarchical-2:secondary".
HIERARCHICAL = re.compile(r"hierarchical-\d+:(primary|secondary|tertiary)")
LEVELS = {"primary": 0, "secondary": 1, "tertiary": 2}


def number(value):
    text = f"{value:.4f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def moved(d, dx, dy):
    """Path data `d` moved by (dx, dy): every absolute coordinate shifted; relative ones stand, but
    for a path's opening move, which is from the origin."""
    tokens = PATH_TOKENS.findall(d)
    out, index, command, first = [], 0, None, True
    while index < len(tokens):
        if tokens[index].isalpha():
            command = tokens[index]
            index += 1
        if command is None:
            raise ValueError(f"path data starts with a number: {d[:40]}")
        absolute = command.isupper()
        steps = PATH_STEPS[command.upper()]
        if not steps:
            out.append(command)
            first = False
            continue
        if first and command == "m":
            # A relative move from nothing is a move to that point.
            command, absolute = "M", True
        out.append(command)
        values = [float(t) for t in tokens[index:index + len(steps)]]
        if len(values) < len(steps):
            raise ValueError(f"path data ends mid-command: {d[-40:]}")
        index += len(steps)
        for value, axis in zip(values, steps):
            if absolute and axis == 0:
                value += dx
            elif absolute and axis == 1:
                value += dy
            out.append(number(value))
        first = False
        # A move's further pairs are lines.
        if command == "M":
            command = "L"
        elif command == "m":
            command = "l"
        while index < len(tokens) and not tokens[index].isalpha():
            values = [float(t) for t in tokens[index:index + len(steps)]]
            index += len(steps)
            for value, axis in zip(values, steps):
                if command.isupper() and axis == 0:
                    value += dx
                elif command.isupper() and axis == 1:
                    value += dy
                out.append(number(value))
    return " ".join(out).replace(" Z", "Z").replace(" z", "z")


def symbol(file):
    """A symbol template's Regular-S glyph: its paths with the glyph's place in the template applied,
    so they stand on Baseline-S, less the left margin, so they start at 0; its width between the
    margins; and its top and bottom, Capline-S and Baseline-S."""
    root = ElementTree.parse(file).getroot()
    by_id = {element.get("id"): element for element in root.iter() if element.get("id")}
    left = float(by_id["left-margin-Regular-S"].get("x1"))
    right = float(by_id["right-margin-Regular-S"].get("x1"))
    top = float(by_id["Capline-S"].get("y1"))
    bottom = float(by_id["Baseline-S"].get("y1"))
    glyph = by_id["Regular-S"]
    place = re.fullmatch(r"\s*matrix\(\s*1\s+0\s+0\s+1\s+(\S+)\s+(\S+)\s*\)\s*", glyph.get("transform", "matrix(1 0 0 1 0 0)"))
    if not place:
        raise ValueError(f"{file}: the Regular-S glyph is placed by more than a move")
    x, y = float(place.group(1)), float(place.group(2))
    paths = []
    for path in glyph.iter(SVG + "path"):
        # A path on more than one layer is drawn at its strongest; one on none, as the primary.
        roles = HIERARCHICAL.findall(path.get("class", ""))
        level = min((LEVELS[role] for role in roles), default=0)
        paths.append({"d": moved(path.get("d"), x - left, y), "level": level})
    return {"width": round(right - left, 4), "top": top, "bottom": bottom, "paths": paths}


# The custom symbols that are Sawyer's own drawings, by name. A symbol set is very often one of
# Apple's SF Symbols exported and changed a little, and Apple licenses those, and pictures much
# like them, for apps on its own devices alone: one must never reach the Android app. So a symbol
# set is left out unless it is named here, and it is named here only when the drawing is wholly
# the app's own (Sawyer, December 2026). Anything else gets one of Google's Material icons in
# Platform/Symbols.kt instead.
OWN_SYMBOLS = set()


def import_symbols(repo, out):
    """The custom symbols in the catalogs that are the app's own drawings (OWN_SYMBOLS), by name,
    first catalog first. Any other is left out, and said so."""
    symbols = {}
    for catalog in IMAGE_CATALOGS:
        for folder, _, files in os.walk(os.path.join(repo, catalog)):
            name, kind = os.path.splitext(os.path.basename(folder))
            if kind != ".symbolset" or name in symbols or "Contents.json" not in files:
                continue
            if name not in OWN_SYMBOLS:
                print(f"import_apple_resources: left out the symbol '{name}': not in OWN_SYMBOLS "
                      "(a symbol made from one of Apple's cannot ship on Android)", file=sys.stderr)
                continue
            with open(os.path.join(folder, "Contents.json")) as f:
                contents = json.load(f)
            svg = next((s["filename"] for s in contents.get("symbols", []) if "filename" in s), None)
            if svg:
                symbols[name] = symbol(os.path.join(folder, svg))
    with open(os.path.join(out, "symbols.json"), "w") as f:
        json.dump(symbols, f, sort_keys=True, separators=(",", ":"))
    return len(symbols)


def component(text):
    """A colour component as Xcode writes it: "0.980", "250" or "0xFA"."""
    text = str(text)
    if text.lower().startswith("0x"):
        return int(text, 16) / 255
    value = float(text)
    return value / 255 if value > 1 else value


# MARK: Sounds

def import_sounds(repo, out):
    sounds_dir = os.path.join(out, "sounds")
    fresh(sounds_dir)
    count = 0
    for folder in SOUND_FOLDERS:
        root = os.path.join(repo, folder)
        if not os.path.isdir(root):
            continue
        for file in sorted(os.listdir(root)):
            name, kind = os.path.splitext(file)
            if kind.lower() not in SOUND_TYPES:
                continue
            source = os.path.join(root, file)
            if kind.lower() == ".caf":
                # Android plays no Core Audio files. 16-bit PCM is what SoundPool decodes fastest.
                target = os.path.join(sounds_dir, name + ".wav")
                if os.path.exists(target):
                    continue
                result = subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16", source, target],
                                        capture_output=True, text=True)
                if result.returncode != 0:
                    sys.exit(f"afconvert couldn't rewrite {file} (this step needs a Mac): {result.stderr}")
            else:
                target = os.path.join(sounds_dir, name + kind.lower())
                if os.path.exists(target):
                    continue
                shutil.copyfile(source, target)
            count += 1
    return count


def import_notification_sounds(repo, res_out):
    """The notifications' sounds as resources: 16-bit PCM, as every other .caf is rewritten."""
    raw_dir = os.path.join(res_out, "raw")
    fresh(raw_dir)
    for name, file in NOTIFICATION_SOUNDS.items():
        source = os.path.join(repo, file)
        target = os.path.join(raw_dir, name + ".wav")
        if os.path.splitext(file)[1].lower() == ".wav":
            shutil.copyfile(source, target)
            continue
        result = subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16", source, target],
                                capture_output=True, text=True)
        if result.returncode != 0:
            sys.exit(f"afconvert couldn't rewrite {file} (this step needs a Mac): {result.stderr}")
    return len(NOTIFICATION_SOUNDS)


# MARK: Strings

def unit(entry):
    return entry.get("stringUnit", {}).get("value")


def plural(variations):
    forms = {form: unit(value) for form, value in variations.get("plural", {}).items()}
    return {form: text for form, text in forms.items() if text is not None}


def convert(localization):
    """One language's entry for a key, as Localization.kt reads it:
    a string; {"p": {form: string}} for a plural; or {"v": string, "s": {name: {"n": argNum,
    "f": specifier, "p": {form: string}}}} for a string with plurals substituted into it."""
    substitutions = {}
    for name, substitution in localization.get("substitutions", {}).items():
        substitutions[name] = {
            "n": substitution.get("argNum", 1),
            "f": substitution.get("formatSpecifier", "lld"),
            "p": plural(substitution.get("variations", {})),
        }
    if "variations" in localization and "plural" in localization["variations"]:
        value = {"p": plural(localization["variations"])}
    else:
        text = unit(localization)
        if text is None:
            return None
        value = {"v": text} if substitutions else text
    if substitutions:
        value["s"] = substitutions
    return value


def import_strings(repo, out):
    strings_dir = os.path.join(out, "strings")
    fresh(strings_dir)
    languages = {}
    for catalog in STRING_CATALOGS:
        with open(os.path.join(repo, catalog)) as f:
            strings = json.load(f)["strings"]
        for key, entry in strings.items():
            for language, localization in entry.get("localizations", {}).items():
                table = languages.setdefault(language, {})
                if key in table:
                    continue
                value = convert(localization)
                # English that only repeats its key is left out: the key is what's shown.
                if value is None or (language == "en" and value == key):
                    continue
                table[key] = value
    for language, table in languages.items():
        with open(os.path.join(strings_dir, language + ".json"), "w") as f:
            json.dump(table, f, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    with open(os.path.join(strings_dir, "languages.json"), "w") as f:
        json.dump(sorted(languages), f)
    return len(languages)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out")
    parser.add_argument("--res-out")
    parser.add_argument("--repo", required=True)
    arguments = parser.parse_args()
    if not arguments.out and not arguments.res_out:
        parser.error("one of --out and --res-out is needed")
    if arguments.res_out:
        sounds = import_notification_sounds(arguments.repo, arguments.res_out)
        print(f"Apple resources: {sounds} notification sounds")
    if not arguments.out:
        return
    out = os.path.join(arguments.out, "apple")
    os.makedirs(out, exist_ok=True)
    images = import_images(arguments.repo, out)
    symbols = import_symbols(arguments.repo, out)
    sounds = import_sounds(arguments.repo, out)
    languages = import_strings(arguments.repo, out)
    files_dir = os.path.join(out, "files")
    fresh(files_dir)
    for file in FILES:
        shutil.copyfile(os.path.join(arguments.repo, file), os.path.join(files_dir, os.path.basename(file)))
    print(f"Apple resources: {images} images, {symbols} symbols, {sounds} sounds, {languages} languages")


if __name__ == "__main__":
    main()
