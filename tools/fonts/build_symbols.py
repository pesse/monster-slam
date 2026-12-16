#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10"
# dependencies = ["fonttools>=4.50", "pillow>=10"]
# ///
"""Baut die Symbolschriften aus den Grafiken des Spiels nach assets/fonts/symbols/ (ADR 0037).

    uv run tools/fonts/build_symbols.py

symbols_color.ttf  Bilder aus assets/ui/ als farbige Bitmap-Glyphen (CBDT), behalten ihre Farbe
symbols_shape.ttf  gezeichnete Formzeichen, nehmen die Textfarbe an

Ein neues Symbol: hier eintragen, Skript laufen lassen, beide Schriften committen.
tests/symbol_font_test.gd meldet jedes Zeichen in UI-Texten, das keine Schrift trägt.
"""
import io
import math
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import newTable
from fontTools.ttLib.tables import BitmapGlyphMetrics as metrics
from fontTools.ttLib.tables import C_B_D_T_ as cbdt
from fontTools.ttLib.tables import E_B_L_C_ as eblc
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
UI = ROOT / "assets/ui"
OUT = ROOT / "assets/fonts/symbols"

# Maße in 1000stel der Schriftgröße, Zeilenhöhe wie Fira Sans, damit ein Symbol keine Zeile
# höher macht. MID ist die halbe Versalhöhe: darauf sitzen die Symbole mittig.
UPEM, ASCENT, DESCENT, MID = 1000, 935, 265, 345

# Schriftgrößen in Pixeln, für die ein eigenes Bild gerechnet wird; die Engine nimmt das nächste.
STRIKES = (16, 20, 24, 32, 48, 64)
PICTURE = 1.14      # Kantenlänge des Bildes je Schriftgröße
PICTURE_ADVANCE = 1.2

PICTURES = {
    "⏩": "gameplay/icons/fast_forward",
    "☠": "gameplay/icons/skull",
    "⚔": "gameplay/icons/swords",
    "⚕": "skill_tree/icons/healing_staff",
    "⚡": "spells/icons/thunder",
    "⛓": "skill_tree/icons/bulwark_portcullis",
    "✍": "skill_tree/icons/scout_feather",
    "✨": "symbols/sparkle",
    "❄": "spells/icons/frost",
    "❤": "gameplay/icons/heart",
    "⭐": "skill_tree/icons/skill_point",
    "🌀": "skill_tree/icons/time_rift",
    "🌙": "skill_tree/icons/time_lull",
    "🌶": "spells/icons/pepper",
    "🍄": "spells/icons/shrink",
    "🏅": "badges/gold",
    "🏆": "statistics/icons/records_trophy",
    "🏥": "skill_tree/icons/healing_tent",
    "🏰": "gameplay/icons/castle",
    "🏹": "symbols/bow",
    "🐌": "skill_tree/icons/time_heavy",
    "🐚": "spells/icons/whisper",
    "👁": "skill_tree/icons/scout_eye",
    "👏": "symbols/applause",
    "👑": "symbols/crown",
    "👝": "skill_tree/icons/healing_pouch",
    "👢": "skill_tree/icons/scout_boots",
    "👹": "gameplay/icons/mini_boss_emblem",
    "💀": "gameplay/icons/skull",
    "💤": "symbols/sleep",
    "💥": "skill_tree/icons/scout_charge",
    "💨": "skill_tree/icons/time_wind",
    "📄": "symbols/page",
    "📖": "gameplay/icons/mastered_book",
    "📜": "main_menu/icons/handbook",
    "🔥": "statistics/icons/streak_flame",
    "🔨": "skill_tree/icons/bulwark_builder",
    "🔭": "spells/icons/insight",
    "🕊": "skill_tree/icons/healing_dove",
    "🕸": "skill_tree/icons/time_web",
    "🚪": "skill_tree/icons/bulwark_gate",
    "🛡": "gameplay/icons/armor",
    "🤔": "skill_tree/icons/time_hourglass",
    "🥾": "skill_tree/icons/scout_winged_boots",
    "🧪": "skill_tree/icons/healing_cabinet",
    "🧱": "skill_tree/icons/bulwark_wall",
    "🩹": "skill_tree/icons/healing_bandage",
    "🪃": "spells/icons/recall",
    "🪨": "skill_tree/icons/bulwark_catapult",
    "🪵": "skill_tree/icons/bulwark_palisade",
    "🪶": "skill_tree/icons/scout_feather",
}


# --- Formzeichen: Konturen als Punktlisten um (0, 0), Einheiten wie UPEM ------

def poly(*points):
    return list(points)


def rect(x0, y0, x1, y1):
    return poly((x0, y0), (x0, y1), (x1, y1), (x1, y0))


def regular(n, r, start=90.0, cx=0.0, cy=0.0):
    return [(cx + r * math.cos(math.radians(start - 360 * i / n)),
             cy + r * math.sin(math.radians(start - 360 * i / n))) for i in range(n)]


def star(outer, inner, cy=-20.0):
    points = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = math.radians(90 - 36 * i)
        points.append((r * math.cos(a), cy + r * math.sin(a)))
    return points


def stroke(points, width):
    """Linienzug mit Gehrung als geschlossene Kontur."""
    half = width / 2
    left, right = [], []
    for i, (x, y) in enumerate(points):
        dirs = []
        if i > 0:
            dirs.append((x - points[i - 1][0], y - points[i - 1][1]))
        if i < len(points) - 1:
            dirs.append((points[i + 1][0] - x, points[i + 1][1] - y))
        normals = [(-dy / math.hypot(dx, dy), dx / math.hypot(dx, dy)) for dx, dy in dirs]
        nx, ny = sum(n[0] for n in normals), sum(n[1] for n in normals)
        length = math.hypot(nx, ny)
        nx, ny = nx / length, ny / length
        reach = half / max(nx * normals[0][0] + ny * normals[0][1], 0.35)
        left.append((x + nx * reach, y + ny * reach))
        right.append((x - nx * reach, y - ny * reach))
    return left + right[::-1]


def hole(points):
    """Gegenläufig, wird ausgespart."""
    return ("hole", points)


def turn(points, degrees):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [(x * c - y * s, x * s + y * c) for x, y in points]


def scaled(points, f):
    return [(x * f, y * f) for x, y in points]


def moved(points, dx, dy):
    return [(x + dx, y + dy) for x, y in points]


def arc(r, start, end, steps=28):
    return [(r * math.cos(math.radians(start + (end - start) * i / steps)),
             r * math.sin(math.radians(start + (end - start) * i / steps))) for i in range(steps + 1)]


TRI = poly((-230, 300), (290, 0), (-230, -300))
SMALL_TRI = scaled(TRI, 0.72)
CHECK = [(-300, -10), (-90, -230), (310, 280)]
CROSS = [(-230, 230), (230, -230)]
BOX = 310
FLAG = poly((-190, 330), (290, 170), (-190, 10))

SHAPES = {
    "↔": (860, [stroke([(-300, 0), (300, 0)], 90), poly((-400, 0), (-190, 190), (-190, -190)),
                poly((400, 0), (190, -190), (190, 190))]),
    "↳": (760, [stroke([(-250, 300), (-250, -110), (130, -110)], 90),
                poly((330, -110), (110, 80), (110, -300))]),
    "↺": (800, [stroke(arc(270, 130, 400), 90),
                moved(turn(poly((200, 0), (-70, 180), (-70, -180)), 130), 207, 174)]),
    "⇒": (860, [rect(-380, 50, 130, 130), rect(-380, -130, 130, -50),
                poly((380, 0), (80, 270), (80, -270))]),
    "■": (720, [rect(-270, -270, 270, 270)]),
    "▶": (740, [TRI]),
    "▷": (740, [TRI, hole(poly((-150, 170), (145, 0), (-150, -170)))]),
    "▸": (560, [SMALL_TRI]),
    "▾": (600, [turn(SMALL_TRI, -90)]),
    "◀": (740, [turn(TRI, 180)]),
    "◂": (560, [turn(SMALL_TRI, 180)]),
    "◆": (720, [regular(4, 340)]),
    "○": (760, [regular(40, 310), hole(regular(40, 220))]),
    "◐": (760, [regular(40, 310), hole(arc(220, -90, 90))]),
    "★": (860, [star(410, 170)]),
    "☆": (860, [star(410, 170), hole(star(255, 106))]),
    "☐": (780, [rect(-BOX, -BOX, BOX, BOX), hole(rect(-230, -230, 230, 230))]),
    "☑": (780, [rect(-BOX, -BOX, BOX, BOX), hole(rect(-230, -230, 230, 230)),
                stroke(scaled(CHECK, 0.52), 95)]),
    "⚑": (700, [rect(-270, -370, -190, 370), FLAG]),
    "⚠": (860, [poly((0, 370), (390, -320), (-390, -320)),
                hole(poly((-48, 130), (48, 130), (34, -90), (-34, -90))),
                hole(rect(-42, -225, 42, -145))]),
    "⛶": (800, [stroke(turn([(-300, 110), (-300, 300), (-110, 300)], 90 * i), 80) for i in range(4)]),
    "✓": (800, [stroke(CHECK, 105)]),
    "✔": (820, [stroke(CHECK, 160)]),
    "✕": (680, [stroke(CROSS, 100), stroke(turn(CROSS, 90), 100)]),
    "✖": (740, [stroke(CROSS, 165), stroke(turn(CROSS, 90), 165)]),
    "✘": (740, [stroke(CROSS, 165), stroke(turn(CROSS, 90), 165)]),
    "⟵": (1080, [stroke([(-300, 0), (470, 0)], 90), poly((-480, 0), (-230, 210), (-230, -210))]),
    "⬆": (760, [rect(-110, -330, 110, 40), poly((0, 370), (320, 20), (-320, 20))]),
    "＋": (720, [rect(-280, -50, 280, 50), rect(-50, -280, 50, 280)]),
}


def area(points):
    return sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]))


def names(chars):
    return {c: f"u{ord(c):04X}" for c in chars}


def builder(chars, advances, family):
    glyph = names(chars)
    fb = FontBuilder(UPEM, isTTF=True)
    fb.setupGlyphOrder([".notdef", *glyph.values()])
    fb.setupCharacterMap({ord(c): g for c, g in glyph.items()})
    hmtx = {".notdef": (500, 0), **{glyph[c]: (a, 0) for c, a in advances.items()}}
    fb.setupHorizontalMetrics(hmtx)
    fb.setupHorizontalHeader(ascent=ASCENT, descent=-DESCENT)
    fb.setupNameTable({"familyName": family, "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=ASCENT, sTypoDescender=-DESCENT, usWinAscent=ASCENT, usWinDescent=DESCENT)
    fb.setupPost()
    fb.font["head"].created = fb.font["head"].modified = 3_600_000_000   # gleiche Eingabe, gleiche Datei
    fb.font.recalcTimestamp = False
    return fb, glyph, hmtx


def build_shapes():
    fb, glyph, hmtx = builder(SHAPES, {c: s[0] for c, s in SHAPES.items()}, "Monster Slam Shapes")
    glyf = {".notdef": TTGlyphPen(None).glyph()}
    for char, (advance, contours) in SHAPES.items():
        pen = TTGlyphPen(None)
        for contour in contours:
            is_hole = isinstance(contour, tuple)
            points = contour[1] if is_hole else contour
            # TrueType füllt rechtsherum (negative Fläche) und spart linksherum aus.
            if (area(points) > 0) != is_hole:
                points = points[::-1]
            points = [(round(x + advance / 2), round(y + MID)) for x, y in points]
            pen.moveTo(points[0])
            for point in points[1:]:
                pen.lineTo(point)
            pen.closePath()
        glyf[glyph[char]] = pen.glyph()
    fb.setupGlyf(glyf)
    fb.setupHorizontalMetrics({g: (a, glyf[g].xMin if glyf[g].numberOfContours else 0)
                               for g, (a, _) in hmtx.items()})
    fb.save(OUT / "symbols_shape.ttf")


def picture(path, size):
    """Das Motiv ohne leeren Rand, mittig in ein Quadrat mit `size` Pixeln gerechnet."""
    image = Image.open(path).convert("RGBA")
    image = image.crop(image.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())
    side = max(image.size)
    square = Image.new("RGBA", (side, side))
    square.paste(image, ((side - image.width) // 2, (side - image.height) // 2))
    # Mit vorab verrechnetem Alpha verkleinern, sonst bekommen die Ränder dunkle Säume.
    return square.convert("RGBa").resize((size, size), Image.Resampling.LANCZOS).convert("RGBA")


def build_pictures():
    advance = round(PICTURE_ADVANCE * UPEM)
    fb, glyph, _ = builder(PICTURES, {c: advance for c in PICTURES}, "Monster Slam Pictures")
    font = fb.font
    font["maxp"] = newTable("maxp")
    font["maxp"].tableVersion = 0x00005000
    font["maxp"].numGlyphs = len(glyph) + 1

    data, locations = newTable("CBDT"), newTable("CBLC")
    data.version = locations.version = 3.0
    data.strikeData, locations.strikes = [], []
    ordered = list(glyph.values())
    for ppem in STRIKES:
        size = round(ppem * PICTURE)
        glyphs = {}
        for char, name in glyph.items():
            png = io.BytesIO()
            picture(UI / f"{PICTURES[char]}.webp", size).save(png, "PNG", optimize=True)
            bitmap = cbdt.cbdt_bitmap_format_17(b"", font)
            bitmap.metrics = metrics.SmallGlyphMetrics()
            bitmap.metrics.height = bitmap.metrics.width = size
            bitmap.metrics.BearingX = round((PICTURE_ADVANCE * ppem - size) / 2)
            bitmap.metrics.BearingY = round(MID / UPEM * ppem + size / 2)
            bitmap.metrics.Advance = round(PICTURE_ADVANCE * ppem)
            bitmap.imageData = png.getvalue()
            glyphs[name] = bitmap
        data.strikeData.append(glyphs)

        strike = eblc.Strike()
        table = strike.bitmapSizeTable
        table.colorRef, table.flags, table.bitDepth = 0, 1, 32
        table.ppemX = table.ppemY = ppem
        table.startGlyphIndex, table.endGlyphIndex = 1, len(ordered)
        for direction in ("hori", "vert"):
            line = eblc.SbitLineMetrics()
            for field in ("caretSlopeNumerator", "caretSlopeDenominator", "caretOffset", "minOriginSB",
                          "minAdvanceSB", "maxBeforeBL", "minAfterBL", "pad1", "pad2"):
                setattr(line, field, 0)
            line.ascender = round(ASCENT / UPEM * ppem)
            line.descender = -round(DESCENT / UPEM * ppem)
            line.widthMax = round(PICTURE_ADVANCE * ppem)
            setattr(table, direction, line)
        index = eblc.eblc_index_sub_table_1(b"", font)
        index.indexFormat, index.imageFormat = 1, 17
        index.firstGlyphIndex, index.lastGlyphIndex = 1, len(ordered)
        index.names = ordered
        strike.indexSubTables = [index]
        locations.strikes.append(strike)
    font["CBDT"], font["CBLC"] = data, locations
    fb.save(OUT / "symbols_color.ttf")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    build_shapes()
    build_pictures()
    for file in sorted(OUT.glob("*.ttf")):
        print(f"{file.relative_to(ROOT)}: {file.stat().st_size / 1024:.0f} KB")
