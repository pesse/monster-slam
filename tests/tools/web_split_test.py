#!/usr/bin/env python3
"""Prüft tools/web/split_pack.py: python3 tests/tools/web_split_test.py -v"""
import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "web"))
import split_pack  # noqa: E402


class SplitTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.folder = Path(self._tmp.name)

    def _export(self, data: bytes) -> None:
        (self.folder / "index.pck").write_bytes(data)
        (self.folder / "index.html").write_text(f"const PACK_PARTS = {split_pack.MARKER};\n")

    def _listed(self) -> list:
        html = (self.folder / "index.html").read_text()
        return json.loads(html.removeprefix("const PACK_PARTS = ").rstrip(";\n"))

    def test_parts_join_to_the_pack(self):
        data = b"GDPC" + bytes(range(256)) * 10
        self._export(data)
        split_pack.split(self.folder, 1000)
        joined = b""
        for part in self._listed():
            chunk = (self.folder / part["file"]).read_bytes()
            self.assertEqual(part["size"], len(chunk))
            self.assertLessEqual(len(chunk), 1000)
            self.assertEqual(part["sha256"], hashlib.sha256(chunk).hexdigest())
            joined += chunk
        self.assertEqual(data, joined)
        self.assertFalse((self.folder / "index.pck").exists())

    def test_second_build_leaves_no_old_parts(self):
        for fill in (b"a", b"b"):
            self._export(b"GDPC" + fill * 2500)
            split_pack.split(self.folder, 1000)
        on_disk = {p.name for p in self.folder.glob("*.pck")}
        self.assertEqual({p["file"] for p in self._listed()}, on_disk)

    def test_rejects_a_broken_pack(self):
        self._export(b"<html>")
        with self.assertRaises(SystemExit):
            split_pack.split(self.folder)

    def test_shell_has_the_marker_once(self):
        shell = (ROOT / "tools" / "web" / "shell.html").read_text(encoding="utf-8")
        self.assertEqual(1, shell.count(split_pack.MARKER))


if __name__ == "__main__":
    unittest.main()
