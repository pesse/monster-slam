# ADR 0037 — Symbole als Grafiken in einer eigenen Schrift

Status: **Angenommen** · Datum: 2026-12-16

## Kontext

Die Oberfläche zeigt Symbole an rund 250 Stellen, die meisten mitten im Text: in Labels,
Knöpfen, Tooltips und gezeichneten Kartenmarken („Gerastet in Welle 3 · ❤ 5“). Weder Fira
Sans noch die eingebaute Schrift der Engine trägt diese Zeichen, der eingebauten fehlen
sogar die Pfeile. Auf dem Desktop springt eine Systemschrift ein, je nach Rechner mit
anderem Aussehen. Im Browser gibt es keine, dort stehen leere Kästchen (#84).

## Entscheidung

1. **Zwei eigene Schriften** unter `assets/fonts/symbols/`, gebaut von
   `tools/fonts/build_symbols.py`:
   - `symbols_color.ttf` trägt Bilder aus `assets/ui/` als farbige Bitmap-Glyphen (CBDT),
     in sechs Größen gerechnet. Sie behalten ihre Farbe.
   - `symbols_shape.ttf` trägt einfarbige Formzeichen (Haken, Sterne, Dreiecke, Pfeile).
     Sie nehmen die Textfarbe an.
2. **Das Theme hängt beide als Ersatzschrift an jede Schrift**, auch an die Standardschrift.
   Texte behalten ihre Unicode-Zeichen. Ein Symbol sieht überall gleich aus.
3. **Vorhandene Grafiken zuerst.** Nur sechs Motive sind neu (`assets/ui/symbols/`).
4. **`tests/symbol_font_test.gd`** prüft jede Theme-Schrift gegen jedes Zeichen in
   `src/`, `scenes/`, `data/skills/` und `data/spells/`.

## Verworfen

- **`TextureRect` und `[img]` je Stelle**, wie #84 es vorsah: Labels, Knöpfe und Tooltips
  können kein Bild im Text. Es hätte rund 250 Umbauten gebraucht, und jedes neue Symbol
  wieder einen.
- **Eine fertige Emoji-Schrift** (Noto Color Emoji): rund 10 MB und ein fremder Stil.

## Folgen

- Ein neues Symbol braucht einen Eintrag im Bauskript und einen Lauf.
- Ein geändertes Icon in `assets/ui/` erscheint im Text erst nach einem neuen Lauf.
- Texte aus Packs können Zeichen enthalten, die der Test nicht sieht.
- Das Herz im Text ist grün wie im HUD.
