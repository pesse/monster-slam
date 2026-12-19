#!/usr/bin/env python3
"""Schreibt die Neuigkeiten, die das Spiel im Dialog „Neuigkeiten“ zeigt: die letzten
Releases mit ihren Notes, neuester zuerst, als JSON [{version, pub_date, notes}] (dasselbe
Format wie `history` in latest.json).

Eine Neuerung ist ein fetter Titel (`**…**` allein auf der Zeile) mit dem Text bis zum
nächsten Titel. Mit `--target web` bleiben nur Neuerungen mit `<!-- web -->`, und Releases
ohne eine solche fallen weg; gezählt wird danach. HTML-Kommentare stehen nicht in der
Ausgabe.

Eingabe ist die GitHub-API-Liste der Releases (`gh api …/releases`, ein JSON-Array).
Entwürfe und Vorabfassungen bleiben draußen. `--current` setzt den gerade veröffentlichten
Release ein, den die API kurz danach noch nicht kennen kann, und schneidet alles danach ab.

  news.py <releases.json> <out.json> [--target desktop|web] [--limit 5]
          [--current <tag> <published_at> <notes-datei>]
"""
import argparse
import json
import re
import sys
from datetime import datetime
from pathlib import Path

LIMIT = 5
WEB_MARK = "<!-- web -->"
_TITLE = re.compile(r"^\*\*[^*].*\*\*\s*(<!--.*?-->\s*)*$")
_COMMENT = re.compile(r"<!--.*?-->", re.S)


def _time(iso: str) -> datetime:
    return datetime.fromisoformat(iso.replace("Z", "+00:00"))


def items(notes: str) -> list:
    """Zerlegt Notes in Neuerungen; Text vor dem ersten Titel ist eine eigene."""
    out, current = [], []
    for line in notes.replace("\r\n", "\n").split("\n"):
        if _TITLE.match(line.strip()) and any(l.strip() for l in current):
            out.append("\n".join(current).strip())
            current = []
        current.append(line)
    if any(l.strip() for l in current):
        out.append("\n".join(current).strip())
    return out


def clean(text: str) -> str:
    lines = [l.rstrip() for l in _COMMENT.sub("", text).split("\n")]
    return "\n".join(lines).strip()


def notes_for(notes: str, target: str) -> str:
    """Die Notes eines Releases für `target`; leer, wenn nichts davon dorthin gehört."""
    parts = items(notes)
    if target == "web":
        parts = [p for p in parts if WEB_MARK in p]
    return "\n\n".join(clean(p) for p in parts)


def build(releases: list, target: str = "desktop", limit: int = LIMIT, current=None) -> list:
    entries = [
        {"tag": r["tag_name"], "pub_date": r["published_at"], "notes": r.get("body") or ""}
        for r in releases
        if not r.get("draft") and not r.get("prerelease") and r.get("published_at")
    ]
    if current:
        tag, published, notes = current
        entries = [e for e in entries if e["tag"] != tag and _time(e["pub_date"]) <= _time(published)]
        entries.append({"tag": tag, "pub_date": published, "notes": notes})
    entries.sort(key=lambda e: _time(e["pub_date"]), reverse=True)
    out = []
    for e in entries:
        text = notes_for(e["notes"], target)
        if not text:
            continue
        out.append({"version": e["tag"].removeprefix("v"), "pub_date": e["pub_date"], "notes": text})
        if len(out) == limit:
            break
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("releases", type=Path)
    ap.add_argument("out", type=Path)
    ap.add_argument("--target", choices=["desktop", "web"], default="desktop")
    ap.add_argument("--limit", type=int, default=LIMIT)
    ap.add_argument("--current", nargs=3, metavar=("TAG", "PUBLISHED", "NOTES_FILE"))
    args = ap.parse_args(argv)
    current = None
    if args.current:
        tag, published, notes_file = args.current
        current = (tag, published, Path(notes_file).read_text(encoding="utf-8"))
    releases = json.loads(args.releases.read_text(encoding="utf-8"))
    news = build(releases, args.target, args.limit, current)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(news, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    print(f">> {args.out}  ({len(news)} Releases, {args.target})", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
