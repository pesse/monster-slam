#!/usr/bin/env python3
"""Sprache und Klassenstufen eines Packs (`language`, `grades`) im Index.

    python3 tests/tools/pack_shelf_test.py
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]
TOOLS = REPO / "tools" / "packs"
sys.path.insert(0, str(TOOLS))

import build_packs as bp  # noqa: E402

CONFIG = {
    "roots": {"language": ["lexemes"]},
    "min_app_version": "0.0.1",
    "open_licenses": ["own"],
    "packs": {
        "zz-fr": {
            "name": "Französisch", "root": "language", "distribution": "open",
            "license": "own", "language": "fr", "grades": [9, 10],
            "include": ["lexemes/fr_*.json"],
        },
        "zz-other": {
            "name": "Fach", "root": "language", "distribution": "open", "license": "own",
            "include": ["lexemes/de_*.json"],
        },
    },
}


class PackShelfTest(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.config = json.loads(json.dumps(CONFIG))
        for name in ("fr_zz.json", "de_zz.json"):
            path = self.root / "language" / "lexemes" / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps([{"id": f"lex.{name}"}]), encoding="utf-8")

    def write_config(self) -> Path:
        path = self.root / "packs.yaml"
        path.write_text(yaml.safe_dump(self.config, allow_unicode=True), encoding="utf-8")
        return path

    def test_index_traegt_sprache_und_stufen(self) -> None:
        args = [
            sys.executable, str(TOOLS / "build_packs.py"), "--config", str(self.write_config()),
            "--source", f"language={self.root / 'language'}", "--out", str(self.root / "dist"),
        ]
        result = subprocess.run(args, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        index = json.loads((self.root / "dist" / "index.json").read_text(encoding="utf-8"))
        by_id = {p["id"]: p for p in index["packs"]}
        self.assertEqual(by_id["zz-fr"]["language"], "fr")
        self.assertEqual(by_id["zz-fr"]["grades"], [9, 10])
        self.assertNotIn("language", by_id["zz-other"])
        self.assertNotIn("grades", by_id["zz-other"])

    def test_unbekannte_sprache_bricht_ab(self) -> None:
        self.config["packs"]["zz-fr"]["language"] = "es"
        with self.assertRaises(bp.BuildError):
            bp.load_config(self.write_config())

    def test_stufen_muessen_aufsteigen(self) -> None:
        for grades in ([10, 9], [9, 9], ["9"], 9, [0]):
            self.config["packs"]["zz-fr"]["grades"] = grades
            with self.subTest(grades=grades), self.assertRaises(bp.BuildError):
                bp.load_config(self.write_config())


if __name__ == "__main__":
    unittest.main()
