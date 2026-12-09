#!/usr/bin/env python3
"""The curated-corpus gate for Boot Bitch translations.

The curated translation corpus is SET IN STONE (the user's ruling): the
hand-written/curated .ts cells must never be changed by a machine-translation
fill.  ``tools/translate_ts.py`` only fills EMPTY cells; its override-rewrite
pass only applies the overrides-TSV rows.  This script is the verification
gate around that contract.

Modes:

  snapshot <ts-dir> <snapshot-file>
      Dump every live FILLED cell (language, source, translation) of every
      boot-bitch_*.ts in <ts-dir> into <snapshot-file> (deterministic
      JSON-lines).  Run this BEFORE a fill run.

  verify <ts-dir> <snapshot-file>
      Re-dump the current filled cells and compare against the snapshot.
      A cell that was filled in the snapshot and is now MISSING or has a
      DIFFERENT value FAILS the gate (exit 1) and is named on stdout.
      Cells filled since the snapshot are additions and pass (the fill may
      only ADD to empty cells).  Exit 0 = the filled cells are byte-unchanged.

  pins <ts-dir> [--overrides PATH] [--button-labels PATH]
      The standing gate: every cell pinned by the overrides TSVs must equal
      its current .ts cell byte-identically (the fill's override-rewrite pass
      would rewrite any mismatch, which the set-in-stone contract forbids).
      A filled .ts cell that differs from its pin FAILS; a pin for a cell the
      .ts still carries EMPTY is a pending fill (OK) and a pin that can never
      verify is reported as a dead pin (never applied, OK).

Cell equality is exact (byte-identical); only live (non-``vanished``) entries
count, and unfinished entries are not corpus cells.  Add ``--legacy`` to cover
the 18 legacy Qt3 catalogs (``boot-bitch-legacy_*.ts``) instead of the modern
23 — the same immutability contract applies to them (they are curated at the
text level and are never filled).

Exit status: 0 = gate passes, 1 = gate fails, 2 = usage error.
"""
from __future__ import annotations

import argparse
import csv
import json
import os
import re
import sys
import xml.etree.ElementTree as ET
from collections import Counter

PLACEHOLDER_RE = re.compile(r"%(?:\d+|n)")

# The 23 shipped modern catalogs (the complete set, the 2026-11-14 purge
# ruling) and the 18 legacy Qt3 catalogs (text-level curated, never filled).
MODERN_LANGS = ("ar", "cs", "da", "de", "el", "es", "fi", "fr", "hu", "it",
                "ja", "ko", "nb", "nl", "no", "pl", "pt", "ro", "ru", "sv",
                "tr", "uk", "zh")
LEGACY_LANGS = ("cs", "da", "de", "el", "es", "fi", "fr", "hu", "it", "nl",
                "no", "pl", "pt", "ro", "ru", "sv", "tr", "uk")

TS_PREFIX = "boot-bitch_"
TS_SUFFIX = ".ts"


# --------------------------------------------------------------------------- #
# .ts reading (same semantics as tools/translate_ts.py)
# --------------------------------------------------------------------------- #

def parse_ts(path: str):
    """Parse a .ts into [(context, source, translation)] for live filled
    entries.

    Mirrors tools/translate_ts.py: only live (non-vanished) entries whose
    translation is non-empty count as corpus cells.  The record is
    per-MESSAGE (the context is part of the cell identity) because the
    legacy Qt3 catalogs legitimately carry different values for the same
    source in different contexts.
    """
    tree = ET.parse(path)
    root = tree.getroot()
    cells = []
    for ctx in root.findall("context"):
        name_el = ctx.find("name")
        context = name_el.text or "" if name_el is not None else ""
        for msg in ctx.findall("message"):
            src_el = msg.find("source")
            tr_el = msg.find("translation")
            if src_el is None or tr_el is None:
                continue
            if tr_el.get("type") == "vanished":
                continue
            source = src_el.text or ""
            translation = tr_el.text or ""
            if translation.strip():
                cells.append((context, source, translation))
    return cells


def catalog_files(ts_dir: str, langs: tuple, prefix: str = TS_PREFIX):
    """The .ts files of the shipped set (nothing outside the set exists)."""
    files = {}
    for lang in langs:
        path = os.path.join(ts_dir, f"{prefix}{lang}{TS_SUFFIX}")
        if not os.path.isfile(path):
            print(f"check_translation_corpus: missing catalog: {path}",
                  file=sys.stderr)
            sys.exit(1)
        files[lang] = path
    return files


# --------------------------------------------------------------------------- #
# Overrides reading (same semantics as tools/translate_ts.py load_overrides)
# --------------------------------------------------------------------------- #

def load_overrides(path: str) -> dict:
    """{source: {target: translation}} with the loader's exact semantics:
    cells stripped, replace-per-source (a later row shadows an earlier one),
    base columns de/fr/es until a ``source<TAB>de`` header row extends the map.
    """
    overrides = {}
    if not os.path.isfile(path):
        print(f"check_translation_corpus: warning: overrides file not found: "
              f"{path}", file=sys.stderr)
        return overrides
    lang_by_col = {1: "de", 2: "fr", 3: "es"}
    with open(path, "r", encoding="utf-8", newline="") as handle:
        reader = csv.reader(handle, delimiter="\t")
        for row in reader:
            if not row:
                continue
            if row[0].lstrip().startswith("#"):
                continue
            cells = [cell.strip() for cell in row]
            while len(cells) < 4:
                cells.append("")
            if cells[0] == "source" and cells[1] == "de":
                lang_by_col = {
                    index: language
                    for index, language in enumerate(cells)
                    if index > 0 and language
                }
                continue
            source = cells[0]
            if not source:
                continue
            entry = {}
            for index, language in lang_by_col.items():
                if index >= len(cells) or not language:
                    continue
                value = cells[index]
                if value:
                    entry[language] = value
            if entry:
                overrides[source] = entry
    return overrides


def override_verifies(source: str, translation: str) -> bool:
    """The verify() gate for override-origin candidates (translate_ts.py):
    non-empty, placeholder multiset equal, newline count equal."""
    if not translation or not translation.strip():
        return False
    if Counter(PLACEHOLDER_RE.findall(translation)) != Counter(
            PLACEHOLDER_RE.findall(source)):
        return False
    if translation.count("\n") != source.count("\n"):
        return False
    return True


# --------------------------------------------------------------------------- #
# Modes
# --------------------------------------------------------------------------- #

def dump_cells(ts_dir: str, langs: tuple, prefix: str = TS_PREFIX):
    """{lang: [(context, source, translation)]} for the live filled cells."""
    return {lang: parse_ts(path)
            for lang, path in catalog_files(ts_dir, langs, prefix).items()}


def mode_snapshot(ts_dir: str, snapshot: str, langs: tuple,
                  prefix: str = TS_PREFIX) -> int:
    cells = dump_cells(ts_dir, langs, prefix)
    total = sum(len(m) for m in cells.values())
    with open(snapshot, "w", encoding="utf-8") as handle:
        for lang in langs:
            for context, source, translation in cells[lang]:
                record = {"lang": lang, "context": context, "source": source,
                          "translation": translation}
                handle.write(json.dumps(record, ensure_ascii=False) + "\n")
    print(f"check_translation_corpus: snapshot {snapshot}: "
          f"{total} filled cells ({len(langs)} catalogs)")
    return 0


def mode_verify(ts_dir: str, snapshot: str, langs: tuple,
                prefix: str = TS_PREFIX) -> int:
    if not os.path.isfile(snapshot):
        print(f"check_translation_corpus: snapshot not found: {snapshot}",
              file=sys.stderr)
        return 2
    before = {}
    with open(snapshot, "r", encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            record = json.loads(line)
            key = (record["context"], record["source"])
            before.setdefault(record["lang"], {})[key] = record["translation"]
    current = dump_cells(ts_dir, langs, prefix)

    failures = []
    additions = 0
    for lang in langs:
        cur = {(context, source): translation
               for context, source, translation in current[lang]}
        for key, value in before.get(lang, {}).items():
            now = cur.get(key)
            if now is None:
                failures.append(f"{lang}: filled cell removed: {key[1]!r}")
            elif now != value:
                failures.append(
                    f"{lang}: filled cell CHANGED: {key[1]!r}\n"
                    f"    before: {value!r}\n    after : {now!r}")
        additions += sum(1 for k in cur if k not in before.get(lang, {}))
    if failures:
        print(f"check_translation_corpus: GATE FAILED — "
              f"{len(failures)} filled cell(s) changed/removed:", file=sys.stderr)
        for failure in failures:
            print("  " + failure, file=sys.stderr)
        return 1
    print(f"check_translation_corpus: gate PASS — filled cells byte-unchanged; "
          f"{additions} addition(s) only")
    return 0


def mode_pins(ts_dir: str, overrides_path: str, button_path: str,
              langs: tuple) -> int:
    if langs != MODERN_LANGS:
        print("check_translation_corpus: pins serves the MODERN 23 only — "
              "the overrides TSV never pins the legacy catalogs (they are "
              "curated at the text level).", file=sys.stderr)
        return 2
    overrides = load_overrides(overrides_path)
    button_labels = load_overrides(button_path)
    effective = {}
    for src, entry in overrides.items():
        effective.setdefault(src, {}).update(entry)
    for src, entry in button_labels.items():
        effective.setdefault(src, {}).update(entry)
    # Per-source view (a pin applies to every occurrence of its source).
    current = {}
    for lang, records in dump_cells(ts_dir, langs).items():
        per_source = {}
        for context, source, translation in records:
            if source in per_source and per_source[source] != translation:
                print(f"check_translation_corpus: multi-occurrence mismatch "
                      f"({lang}): {source!r}", file=sys.stderr)
                sys.exit(1)
            per_source[source] = translation
        current[lang] = per_source

    failures = []
    dead_pins = 0
    pending = 0
    pinned = 0
    for src, entry in effective.items():
        for lang, value in entry.items():
            pinned += 1
            ts_value = current[lang].get(src)
            if ts_value is None:
                if override_verifies(src, value):
                    pending += 1
                else:
                    dead_pins += 1
                continue
            if ts_value != value:
                failures.append(
                    f"{lang}: pinned cell drifted: {src!r}\n"
                    f"    pin: {value!r}\n    .ts: {ts_value!r}")
    if failures:
        print(f"check_translation_corpus: PINS GATE FAILED — "
              f"{len(failures)} pinned cell(s) differ from the catalog:",
              file=sys.stderr)
        for failure in failures:
            print("  " + failure, file=sys.stderr)
        return 1
    print(f"check_translation_corpus: pins gate PASS — {pinned} pinned "
          f"cell(s), {pending} pending fill(s), {dead_pins} dead pin(s), "
          f"0 drift")
    return 0


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="The curated-translation-corpus gate.")
    sub = parser.add_subparsers(dest="mode", required=True)

    p = sub.add_parser("snapshot", help="snapshot the filled cells")
    p.add_argument("ts_dir")
    p.add_argument("snapshot")
    p.add_argument("--legacy", action="store_true",
                   help="the 18 legacy Qt3 catalogs (boot-bitch-legacy_*.ts) "
                        "instead of the shipped modern 23")

    p = sub.add_parser("verify", help="verify the filled cells are unchanged")
    p.add_argument("ts_dir")
    p.add_argument("snapshot")
    p.add_argument("--legacy", action="store_true",
                   help="the 18 legacy Qt3 catalogs instead of the modern 23")

    p = sub.add_parser("pins", help="verify every pinned cell equals the .ts")
    p.add_argument("ts_dir")
    p.add_argument("--legacy", action="store_true",
                   help="the 18 legacy Qt3 catalogs instead of the modern 23")
    p.add_argument("--overrides",
                   default=os.path.join(
                       os.path.dirname(os.path.abspath(__file__)),
                       "translate_overrides.tsv"))
    p.add_argument("--button-labels",
                   default=os.path.join(
                       os.path.dirname(os.path.abspath(__file__)),
                       "button-labels.tsv"))
    return parser


def main(argv=None) -> int:
    args = build_arg_parser().parse_args(argv)
    langs = LEGACY_LANGS if args.legacy else MODERN_LANGS
    prefix = "boot-bitch-legacy_" if args.legacy else TS_PREFIX
    if args.mode == "snapshot":
        return mode_snapshot(args.ts_dir, args.snapshot, langs, prefix)
    if args.mode == "verify":
        return mode_verify(args.ts_dir, args.snapshot, langs, prefix)
    if args.mode == "pins":
        return mode_pins(args.ts_dir, args.overrides, args.button_labels, langs)
    return 2


if __name__ == "__main__":
    sys.exit(main())
