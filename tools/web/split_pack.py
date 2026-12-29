#!/usr/bin/env python3
"""Zerlegt index.pck der Browser-Fassung in Teile und trägt sie in index.html ein (ADR 0038),
dann schreibt es den Service Worker sw.js mit der Liste dieser Fassung (ADR 0041).

  tools/web/split_pack.py exports/web ["0.62.0 (bf6378c)"]

Die Teile heißen index-<Nummer>-<Hash>.pck. Teile eines früheren Laufs und die ganze
index.pck verschwinden aus dem Ordner. Zusammengesetzt wird in tools/web/shell.html. Das
zweite Argument ist die Fassung, wie der Spieler sie sieht.
"""
import hashlib
import json
import re
import sys
from pathlib import Path

PART_BYTES = 8_000_000
MARKER = "/*PACK_PARTS*/null"
VERSION_MARKER = "/*MS_VERSION*/''"
PART_NAME = re.compile(r"index-\d{2}-[0-9a-f]{12}\.pck")
SW_TEMPLATE = Path(__file__).with_name("sw.js")
SW_MARKER = "/*SW_MANIFEST*/null"
# Was der Export neben dem Pack schreibt: Seite, Programm, Worklets, Bilder.
SHELL_FILE = re.compile(r"index(\.[a-z.-]+)?\.(html|js|wasm|png)")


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


def write_version(folder: Path, label: str) -> None:
    """Trägt die sichtbare Fassung in index.html ein; muss vor write_service_worker laufen."""
    page = folder / "index.html"
    html = page.read_text(encoding="utf-8")
    if html.count(VERSION_MARKER) != 1:
        raise SystemExit(f"split_pack.py: {page} enthält {VERSION_MARKER} nicht genau einmal.")
    page.write_text(html.replace(VERSION_MARKER, json.dumps(label)), encoding="utf-8")


def write_service_worker(folder: Path, label: str = "", template: Path = SW_TEMPLATE) -> dict:
    """Schreibt folder/sw.js; die Fassung ist ein Hash über Namen und Inhalte aller Dateien."""
    source = template.read_text(encoding="utf-8")
    if source.count(SW_MARKER) != 1:
        raise SystemExit(f"split_pack.py: {template} enthält {SW_MARKER} nicht genau einmal.")
    names = sorted(p.name for p in folder.iterdir()
                   if p.is_file() and (SHELL_FILE.fullmatch(p.name) or PART_NAME.fullmatch(p.name)))
    if "index.html" not in names:
        raise SystemExit(f"split_pack.py: {folder}/index.html fehlt.")
    files = []
    for name in names:
        data = (folder / name).read_bytes()
        files.append({"file": name, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()})
    lines = "".join(f"{f['file']}:{f['sha256']}\n" for f in files)
    manifest = {"version": hashlib.sha256(lines.encode()).hexdigest()[:16], "label": label, "files": files}
    (folder / "sw.js").write_text(source.replace(SW_MARKER, json.dumps(manifest)), encoding="utf-8")
    return manifest


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3):
        raise SystemExit(__doc__)
    label = sys.argv[2] if len(sys.argv) == 3 else ""
    result = split(Path(sys.argv[1]))
    write_version(Path(sys.argv[1]), label)
    print(f"split_pack.py: {len(result)} Teile, zusammen {sum(p['size'] for p in result)} Bytes.")
    manifest = write_service_worker(Path(sys.argv[1]), label)
    print(f"split_pack.py: sw.js, Fassung {manifest['version']}, {len(manifest['files'])} Dateien.")
