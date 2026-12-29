#!/usr/bin/env python3
"""Check that every localizable string in the App Intents metadata has a catalog entry.

Why this needs a script: Intent copy that lives in a Swift package is **not extracted**
into any String Catalog. The AppIntents metadata records each `title` /
`IntentDescription` / `@Parameter(title:)` / `DisplayRepresentation` as a bare key, and
the system resolves that key against the *linking target's main bundle* — the compiler
even rejects a non-main bundle ("AppIntents requires 'LocalizedStringResource' to use the
main bundle"). So the keys have to be carried as **manual entries** in the app target's
`Localizable.xcstrings`, and nothing in the build tells you when they drift.

A missing key is invisible: the build is green and the app is fine in the source
language — only the translated build falls back to English.

Usage, after a build:
    # one target
    python3 check_intent_copy_localization.py --app path/to/MyApp.app \
        --catalog MyApp/Localizable.xcstrings
    # newest build of MyApp.app in DerivedData, by product name (not scheme name)
    python3 check_intent_copy_localization.py --name MyApp --catalog MyApp/Localizable.xcstrings
    # every target that links the intents, listed once in a file you commit
    python3 check_intent_copy_localization.py --config intent-copy-targets.json

Without a build (runs anywhere, so it fits CI on Linux):
    # every key in every String Catalog has a value in every language the catalogs use
    python3 check_intent_copy_localization.py --catalogs-only

The config names each bundle by its path inside the .app ("" is the app itself) and its
catalog relative to --root (default: the Git repository that contains the working directory):
    {"name": "MyApp", "targets": [
        {"bundle": "", "catalog": "MyApp/Localizable.xcstrings"},
        {"bundle": "PlugIns/MyWidgetExtension.appex", "catalog": "MyWidget/Localizable.xcstrings"}]}

Not covered here: `IntentDialog` strings. They are built inside `perform()` and never
reach the metadata, so this script can't see them. To inventory those, temporarily give
the package a `defaultLocalization` plus a `Resources/Localizable.xcstrings`, build, and
read the keys Xcode extracts into it (then revert — a package catalog is never consulted
for intent copy).

Exit status: 0 when every metadata key is present in the catalog, 1 when keys are missing
(with --fail-on untranslated, also when a translation is) or nothing could be checked,
2 on a usage error. With --catalogs-only, 1 means an untranslated key.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import subprocess
import sys

DERIVED_DATA = os.path.expanduser("~/Library/Developer/Xcode/DerivedData")


def find_repo_root(start: str) -> str:
    """Nearest ancestor of `start` that holds a `.git` entry, else `start` itself.

    Resolved from the working directory rather than this file, so the result does not
    depend on where the skill is installed (`skills/`, `.claude/skills/`, `~/.agents/skills/`).
    """
    here = os.path.abspath(start)
    while True:
        if os.path.exists(os.path.join(here, ".git")):
            return here
        parent = os.path.dirname(here)
        if parent == here:
            return os.path.abspath(start)
        here = parent


REPO_ROOT = find_repo_root(os.getcwd())


def find_app(name: str) -> str | None:
    """Newest built `name`.app in DerivedData, preferring a simulator build.

    The DerivedData folder is named after the project, which can differ from the product.
    """
    pattern = os.path.join(DERIVED_DATA, "*", "Build", "Products", "*", f"{name}.app")
    candidates = [p for p in glob.glob(pattern) if os.path.isdir(p)]
    if not candidates:
        return None
    candidates.sort(key=lambda p: ("simulator" not in p, -os.path.getmtime(p)))
    return candidates[0]


def localizable_keys(actionsdata: dict) -> dict[str, set[str]]:
    """Every string the metadata expects to resolve, grouped by the slot it came from.

    Excludes `parameterSummary` format strings: those are emitted into the app target's
    catalog by the AppShortcuts extractor, so they are never missing.
    """
    groups: dict[str, set[str]] = {}

    def add(group: str, node) -> None:
        # Schema macros emit properties with an empty title (the system supplies the
        # display name from the schema), and an empty key can't be a catalog entry.
        if isinstance(node, dict) and node.get("key"):
            groups.setdefault(group, set()).add(node["key"])

    for action in actionsdata.get("actions", {}).values():
        add("intent title", action.get("title"))
        description = action.get("descriptionMetadata", {})
        add("intent description", description.get("descriptionText"))
        add("category name", description.get("categoryName", {}).get("title"))
        for keyword in description.get("searchKeywords", []):
            add("search keyword", keyword)
        for parameter in action.get("parameters", []):
            add("parameter title", parameter.get("title"))
            add("parameter description", parameter.get("parameterDescription"))

    def walk(node, group: str) -> None:
        if isinstance(node, dict):
            for key, value in node.items():
                if key in ("title", "subtitle", "name", "displayName"):
                    add(group, value)
                walk(value, group)
        elif isinstance(node, list):
            for value in node:
                walk(value, group)

    walk(actionsdata.get("entities", {}), "entity display")
    walk(actionsdata.get("enums", {}), "enum display")
    return groups


def is_translated(localization: dict) -> bool:
    """True when every unit has a value and none is still marked `new`.

    `needs_review` and `machine_translated` values ship like any other, so they count.
    Plural and device variations nest their units, so the whole entry is walked.
    """
    if "stringSet" in localization:
        phrases = localization["stringSet"]
        return bool(phrases.get("values")) and phrases.get("state") != "new"
    units = []

    def walk(node) -> None:
        if isinstance(node, dict):
            for key, value in node.items():
                if key == "stringUnit":
                    units.append(value)
                else:
                    walk(value)

    walk(localization)
    return bool(units) and all(
        unit.get("value") and unit.get("state") != "new" for unit in units
    )


def target_locales(catalog: dict) -> list[str]:
    """Every language the catalog holds besides its source language."""
    found = {code for entry in catalog["strings"].values() for code in entry.get("localizations", {})}
    return sorted(found - {catalog.get("sourceLanguage")})


def needs_translation(path: str, key: str, entry: dict, source: str) -> bool:
    """False for a key with nothing to translate: opted out, blank, or an unset Info.plist value."""
    if entry.get("shouldTranslate") is False or not key.strip():
        return False
    if path.endswith("InfoPlist.xcstrings"):
        unit = entry.get("localizations", {}).get(source, {}).get("stringUnit")
        return unit is None or bool(unit.get("value"))
    return True


def check_catalogs(locale: str | None) -> int:
    """Report untranslated keys in every String Catalog of the repository; return the count."""
    try:
        listed = subprocess.run(
            ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "*.xcstrings"],
            cwd=REPO_ROOT, stdout=subprocess.PIPE, encoding="utf-8", check=True,
        ).stdout
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"error: cannot list the catalogs in {REPO_ROOT}: {error}", file=sys.stderr)
        return 1
    catalogs = {}
    for path in sorted(filter(None, listed.split("\0"))):
        with open(os.path.join(REPO_ROOT, path), encoding="utf-8") as handle:
            catalogs[path] = json.load(handle)
    # A catalog that has no Japanese yet does not reveal that it should, so every catalog is
    # held to the languages of all of them.
    locales = {locale} if locale else {
        code for data in catalogs.values() for code in [data.get("sourceLanguage"), *target_locales(data)]
    }

    total = checked = 0
    for path, data in catalogs.items():
        source = data.get("sourceLanguage")
        for code in sorted(locales - {source}):
            rows = [
                key for key, entry in sorted(data["strings"].items())
                if needs_translation(path, key, entry, source)
                and not is_translated(entry.get("localizations", {}).get(code, {}))
            ]
            print(f"{path}: {len(data['strings'])} keys, {len(rows)} untranslated in {code}")
            for key in rows:
                print(f"    UNTRANSLATED ({code}) {key!r}")
            total += len(rows)
            checked += 1
    if not checked:
        print(f"error: no String Catalog under {REPO_ROOT} has a language to check", file=sys.stderr)
        return 1
    return total


def check(bundle: str, catalog: str, locale: str | None, fail_on: str) -> int:
    """Report the gaps and return how many of them count as a failure."""
    data_path = os.path.join(bundle, "Metadata.appintents", "extract.actionsdata")
    mac_path = os.path.join(bundle, "Contents", "Resources", "Metadata.appintents", "extract.actionsdata")
    if not os.path.exists(data_path) and os.path.exists(mac_path):
        data_path = mac_path
    label = f"{os.path.basename(bundle)} → {os.path.relpath(catalog, REPO_ROOT)}"
    if not os.path.exists(data_path):
        print(f"{label}\n  error: {data_path} not found", file=sys.stderr)
        return 1

    with open(data_path) as handle:
        groups = localizable_keys(json.load(handle))
    if not os.path.exists(catalog):
        print(f"{label}\n  error: {catalog} not found", file=sys.stderr)
        return 1
    with open(catalog) as handle:
        catalog_data = json.load(handle)
    strings = catalog_data["strings"]
    locales = [locale] if locale else target_locales(catalog_data)

    missing: list[tuple[str, str]] = []
    untranslated: dict[str, list[tuple[str, str]]] = {code: [] for code in locales}
    for group, keys in sorted(groups.items()):
        for key in sorted(keys):
            entry = strings.get(key)
            if entry is None:
                missing.append((group, key))
            elif entry.get("shouldTranslate") is not False:
                for code in locales:
                    if not is_translated(entry.get("localizations", {}).get(code, {})):
                        untranslated[code].append((group, key))

    total = sum(len(keys) for keys in groups.values())
    print(f"{label}")
    summary = [f"{total} metadata keys", f"{len(missing)} missing"]
    summary += [f"{len(rows)} untranslated in {code}" for code, rows in untranslated.items()]
    if not locales:
        summary.append("no translated language in the catalog")
    print(f"  {' / '.join(summary)}")
    for tag, rows in [("MISSING", missing)] + [(f"UNTRANSLATED ({c})", r) for c, r in untranslated.items()]:
        for group, key in rows:
            print(f"    {tag} [{group}] {key!r}")
    if fail_on == "untranslated":
        return len(missing) + sum(len(rows) for rows in untranslated.values())
    return len(missing)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--app", help="path to the built .app")
    parser.add_argument("--name", help="product name to look for in DerivedData when --app is not given")
    parser.add_argument("--catalog", help="the String Catalog to check --app / --name against")
    parser.add_argument("--config", help="JSON file that lists every target and its catalog")
    parser.add_argument("--catalogs-only", action="store_true",
                        help="read no build: check that every String Catalog in the repository is translated")
    parser.add_argument("--locale", help="report untranslated keys for this language only "
                        "(default: every language in the catalog except the source language)")
    parser.add_argument("--fail-on", choices=["missing", "untranslated"], default="missing",
                        help="what makes the exit status 1 (default: missing keys only)")
    parser.add_argument("--root", help="directory the config's catalogs are relative to "
                        "(default: the Git repository that contains the working directory)")
    args = parser.parse_args(argv)

    global REPO_ROOT
    if args.root:
        REPO_ROOT = os.path.abspath(args.root)

    if args.catalogs_only:
        if args.app or args.name or args.catalog or args.config:
            parser.error("--catalogs-only reads every catalog and no build: drop --app / --name / --catalog / --config")
        return 1 if check_catalogs(args.locale) else 0

    config = {}
    if args.config:
        with open(args.config) as handle:
            config = json.load(handle)
    if not (args.catalog or config.get("targets")):
        parser.error("say what to check: --catalog for one target, or --config for all of them")

    name = args.name or config.get("name")
    if not (args.app or name):
        parser.error("say which build to read: --app PATH or --name PRODUCT")
    app = args.app or find_app(name)
    if not app:
        print(f"error: no built {name}.app found under {DERIVED_DATA}. Build first.", file=sys.stderr)
        return 1
    print(f"reading {app}")

    if args.catalog:
        return 1 if check(app, args.catalog, args.locale, args.fail_on) else 0

    missing = 0
    for target in config["targets"]:
        missing += check(
            os.path.join(app, target["bundle"]) if target["bundle"] else app,
            os.path.join(REPO_ROOT, target["catalog"]),
            args.locale,
            args.fail_on,
        )
    return 1 if missing else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
