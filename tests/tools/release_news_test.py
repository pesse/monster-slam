#!/usr/bin/env python3
"""Prüft tools/release/news.py: python3 tests/tools/release_news_test.py -v"""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "release"))
import news  # noqa: E402


def release(tag, day, body, draft=False, prerelease=False):
    return {"tag_name": tag, "published_at": f"2026-12-{day:02d}T10:00:00Z", "body": body,
            "draft": draft, "prerelease": prerelease}


MIXED = (
    "**Neue Karten** <!-- web -->\r\n"
    "Weltkarten aus der Luft.\r\n\r\n"
    "**Latein**\r\n"
    "Neue Vokabeln.\r\n"
)


class NewsTest(unittest.TestCase):
    def test_newest_first_without_drafts_and_prereleases(self):
        out = news.build([
            release("v0.1.0", 1, "**A**\nalt"),
            release("v0.3.0", 3, "**C**\nneu"),
            release("v0.2.0", 2, "**B**\nmitte"),
            release("v0.4.0", 4, "**D**", draft=True),
            release("v0.5.0", 5, "**E**", prerelease=True),
        ])
        self.assertEqual(["0.3.0", "0.2.0", "0.1.0"], [e["version"] for e in out])

    def test_limit(self):
        out = news.build([release(f"v0.{i}.0", i, f"**T{i}**") for i in range(1, 9)])
        self.assertEqual(news.LIMIT, len(out))
        self.assertEqual("0.8.0", out[0]["version"])

    def test_current_release_is_added_and_later_ones_dropped(self):
        out = news.build(
            [release("v0.1.0", 1, "**A**"), release("v0.3.0", 9, "**später**"),
             release("v0.2.0", 2, "alter Text")],
            current=("v0.2.0", "2026-12-02T10:00:00Z", "**B**\nneuer Text"))
        self.assertEqual(["0.2.0", "0.1.0"], [e["version"] for e in out])
        self.assertIn("neuer Text", out[0]["notes"])

    def test_desktop_keeps_everything_without_comments(self):
        out = news.build([release("v0.1.0", 1, MIXED)])
        self.assertEqual("**Neue Karten**\nWeltkarten aus der Luft.\n\n**Latein**\nNeue Vokabeln.",
                         out[0]["notes"])

    def test_web_keeps_only_marked_items(self):
        out = news.build([release("v0.1.0", 1, MIXED)], target="web")
        self.assertEqual("**Neue Karten**\nWeltkarten aus der Luft.", out[0]["notes"])

    def test_web_drops_releases_without_marked_item_before_counting(self):
        rels = [release(f"v0.{i}.0", i, f"**T{i}** <!-- web -->" if i % 2 else f"**T{i}**")
                for i in range(1, 13)]
        out = news.build(rels, target="web")
        self.assertEqual(["0.11.0", "0.9.0", "0.7.0", "0.5.0", "0.3.0"], [e["version"] for e in out])

    def test_notes_without_titles_are_one_item(self):
        self.assertEqual(["Nur ein Satz.\nZweite Zeile."], news.items("Nur ein Satz.\nZweite Zeile."))
        self.assertEqual([], news.build([release("v0.1.0", 1, "Ohne Titel.")], target="web"))

    def test_mark_in_body_counts(self):
        out = news.build([release("v0.1.0", 1, "**A**\nText <!-- web -->\n**B**\nRest")], target="web")
        self.assertEqual("**A**\nText", out[0]["notes"])


if __name__ == "__main__":
    unittest.main()
