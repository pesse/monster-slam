#!/usr/bin/env python3
"""Nummeriert das Handbuch nach der Reihenfolge in docs/handbuch/README.md (ADR 0019).

Die Nummer eines Kapitels ist seine Stelle in der Liste unter „## Inhalt“. Das Skript
schreibt sie in die Liste selbst, in den Titel jedes Kapitels („# 5. …“), in jeden Verweis
„[Kapitel N](datei.md)“ und in die Blätterzeile unter der letzten Linie.

    python3 tools/handbook/renumber.py          # schreibt
    python3 tools/handbook/renumber.py --check  # meldet nur, Exit 1 bei Abweichung
"""
import re
import sys
from pathlib import Path

DIR = Path(__file__).resolve().parents[2] / "docs" / "handbuch"
INDEX = "README.md"
ITEM = re.compile(r"^\d+\.(\s+\[(.+)\]\(([^)#]+\.md)\).*)$")
TITLE = re.compile(r"^#\s+\d+\.\s+")
REFERENCE = re.compile(r"\[Kapitel \d+(: [^\]]+)?\]\(([^)#]+\.md)(#[^)]*)?\)")


def chapters(index: str) -> list[tuple[str, str]]:
    out, inside = [], False
    for line in index.split("\n"):
        if line.startswith("## "):
            inside = line.strip() == "## Inhalt"
            continue
        m = ITEM.match(line) if inside else None
        if m:
            out.append((m.group(3), m.group(2)))
    return out


def renumber_index(index: str) -> str:
    lines, inside, n = index.split("\n"), False, 0
    for i, line in enumerate(lines):
        if line.startswith("## "):
            inside = line.strip() == "## Inhalt"
            continue
        m = ITEM.match(line) if inside else None
        if m:
            n += 1
            lines[i] = f"{n}.{m.group(1)}"
    return "\n".join(lines)


def footer(order: list[tuple[str, str]], at: int) -> str:
    parts = []
    if at > 0:
        file, title = order[at - 1]
        parts.append(f"← [{at}. {title}]({file})")
    parts.append(f"[Inhalt]({INDEX})")
    if at + 1 < len(order):
        file, title = order[at + 1]
        parts.append(f"[{at + 2}. {title}]({file}) →")
    return " · ".join(parts)


def renumber_chapter(text: str, at: int | None, order: list[tuple[str, str]],
                     numbers: dict[str, int]) -> str:
    def reference(m: re.Match) -> str:
        target = m.group(2)
        if target not in numbers:
            return m.group(0)
        return f"[Kapitel {numbers[target]}{m.group(1) or ''}]({target}{m.group(3) or ''})"

    body, sep, tail = text.rpartition("\n---\n")
    if not sep:
        body, tail = text, ""
    body = REFERENCE.sub(reference, body)
    if at is None:
        return body + (sep + tail if sep else "")
    body = TITLE.sub(f"# {at + 1}. ", body, count=1)
    if not sep:
        return body
    return f"{body}\n---\n\n{footer(order, at)}\n"


def main() -> int:
    check = "--check" in sys.argv
    index_path = DIR / INDEX
    index = index_path.read_text(encoding="utf-8")
    order = chapters(index)
    numbers = {file: i + 1 for i, (file, _) in enumerate(order)}
    wanted = {index_path: renumber_chapter(renumber_index(index), None, order, numbers)}
    for i, (file, _) in enumerate(order):
        path = DIR / file
        wanted[path] = renumber_chapter(path.read_text(encoding="utf-8"), i, order, numbers)
    for path in sorted(DIR.glob("*.md")):
        if path not in wanted:
            wanted[path] = renumber_chapter(path.read_text(encoding="utf-8"), None, order,
                                            numbers)
    changed = [p for p, text in wanted.items() if p.read_text(encoding="utf-8") != text]
    for path in changed:
        if check:
            print(f"nicht nummeriert: {path.name}")
        else:
            path.write_text(wanted[path], encoding="utf-8", newline="\n")
            print(f"nummeriert: {path.name}")
    return 1 if check and changed else 0


if __name__ == "__main__":
    sys.exit(main())
