#!/usr/bin/env python3
"""Zerlegt index.pck der Browser-Fassung in Teile und trägt sie in index.html ein (ADR 0038).

  tools/web/split_pack.py exports/web

Die Teile heißen index-<Nummer>-<Hash>.pck. Teile eines früheren Laufs und die ganze
index.pck verschwinden aus dem Ordner. Zusammengesetzt wird in tools/web/shell.html.
"""
import hashlib
import json
import re
import sys
from pathlib import Path

PART_BYTES = 8_000_000
MARKER = "/*PACK_PARTS*/null"
PART_NAME = re.compile(r"index-\d{2}-[0-9a-f]{12}\.pck")


def split(folder: Path, part_bytes: int = PART_BYTES) -> list[dict]:
    page = folder / "index.html"
    html = page.read_text(encoding="utf-8")
    if html.count(MARKER) != 1:
        raise SystemExit(f"split_pack.py: {page} enthält {MARKER} nicht genau einmal.")
    pack = folder / "index.pck"
    data = pack.read_bytes()
    if data[:4] != b"GDPC":
        raise SystemExit(f"split_pack.py: {pack} ist kein Godot-Pack.")

    for stale in sorted(folder.iterdir()):
        if PART_NAME.fullmatch(stale.name):
            stale.unlink()
    parts = []
    for number, start in enumerate(range(0, len(data), part_bytes)):
        chunk = data[start : start + part_bytes]
        digest = hashlib.sha256(chunk).hexdigest()
        name = f"index-{number:02d}-{digest[:12]}.pck"
        (folder / name).write_bytes(chunk)
        parts.append({"file": name, "size": len(chunk), "sha256": digest})
    page.write_text(html.replace(MARKER, json.dumps(parts)), encoding="utf-8")
    pack.unlink()
    return parts


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    result = split(Path(sys.argv[1]))
    print(f"split_pack.py: {len(result)} Teile, zusammen {sum(p['size'] for p in result)} Bytes.")
