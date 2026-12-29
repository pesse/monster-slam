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
        self.assertEqual(1, shell.count(split_pack.VERSION_MARKER))

    def test_the_page_names_its_version(self):
        page = self.folder / "index.html"
        page.write_text(f"window.MS_VERSION = {split_pack.VERSION_MARKER};\n")
        split_pack.write_version(self.folder, "1.2.3 (abc1234)")
        self.assertEqual('window.MS_VERSION = "1.2.3 (abc1234)";\n', page.read_text())


class ServiceWorkerTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.folder = Path(self._tmp.name)
        (self.folder / "index.pck").write_bytes(b"GDPC" + b"x" * 2500)
        (self.folder / "index.html").write_text(f"const PACK_PARTS = {split_pack.MARKER};\n")
        for name in ("index.js", "index.wasm", "index.audio.worklet.js", "index.apple-touch-icon.png"):
            (self.folder / name).write_bytes(name.encode())
        (self.folder / "staticwebapp.config.json").write_text("{}")
        split_pack.split(self.folder, 1000)

    def _manifest(self) -> dict:
        source = (self.folder / "sw.js").read_text()
        line = next(l for l in source.splitlines() if l.startswith("const MANIFEST = "))
        return json.loads(line.removeprefix("const MANIFEST = ").rstrip(";"))

    def test_lists_page_program_and_parts_with_hashes(self):
        split_pack.write_service_worker(self.folder)
        files = {f["file"]: f for f in self._manifest()["files"]}
        parts = {p.name for p in self.folder.glob("index-*.pck")}
        self.assertEqual({"index.html", "index.js", "index.wasm", "index.audio.worklet.js",
                          "index.apple-touch-icon.png"} | parts, set(files))
        html = (self.folder / "index.html").read_bytes()
        self.assertEqual(hashlib.sha256(html).hexdigest(), files["index.html"]["sha256"])
        self.assertEqual(len(html), files["index.html"]["size"])

    def test_version_follows_the_content(self):
        first = split_pack.write_service_worker(self.folder)["version"]
        self.assertEqual(first, split_pack.write_service_worker(self.folder)["version"])
        (self.folder / "index.wasm").write_bytes(b"neu")
        self.assertNotEqual(first, split_pack.write_service_worker(self.folder)["version"])

    def test_carries_the_label_for_the_update_text(self):
        split_pack.write_service_worker(self.folder, "1.2.3 (abc1234)")
        self.assertEqual("1.2.3 (abc1234)", self._manifest()["label"])

    def test_template_has_the_marker_once(self):
        source = split_pack.SW_TEMPLATE.read_text(encoding="utf-8")
        self.assertEqual(1, source.count(split_pack.SW_MARKER))


if __name__ == "__main__":
    unittest.main()
