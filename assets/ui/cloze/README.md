# Lückentext – Pergamentrolle

Verlustfreie RGBA-WebPs für 1152 × 648. Alle Dateien gibt es zusätzlich mit @2x vor der Endung. Dafür Maße und Slice-Ränder in Texturpixeln verdoppeln und mit halber Skalierung anzeigen.

| Datei | Größe | Slice links / oben / rechts / unten |
|---|---|---|
| scroll_body.webp | 512 × 512 | 48 / 48 / 48 / 48 |
| scroll_roll.webp | 1024 × 96 | 96 / 0 / 96 / 0 |
| gap_empty.webp | 96 × 48 | 12 / 12 / 12 / 12 |
| gap_focus.webp | 96 × 48 | 12 / 12 / 12 / 12 |
| gap_right.webp | 96 × 48 | 12 / 12 / 12 / 12 |
| gap_wrong.webp | 96 × 48 | 12 / 12 / 12 / 12 |
| divider.webp | 512 × 24 | 48 / 0 / 48 / 0 |

In Godot NinePatchRect mit STRETCH und sichtbarer Mitte verwenden. Für eine Tafel W × H zuerst die Fläche bei (40, 48) mit Größe (W − 80) × (H − 96) zeichnen. Rollen mit W × 96 bei (0, 0) und (0, H − 96) darüberlegen, die untere vertikal spiegeln. Die Zierlinie links vom Untertitel setzen und rechts horizontal gespiegelt wiederholen. Rollen und Linien nur horizontal dehnen.

Die Vorschau zeigt 1040 × 380 bei (56, 184) mit allen Feldzuständen. Der Screenshot liefert das HUD. Schrift und Symbole auf der Tafel ergänzt das Spiel.

## Herstellung

Eingebautes Imagegen mit sources/prompt.txt und den Referenzen variant-1-scroll.png und result.png aus ../bosses/sources/cloze-mockups/. Rohbild in sources/atlas.png. In diesem Ordner mit Node.js und FFmpeg über `node sources/build.cjs` exportieren. Der Export vergleicht Alpha und sichtbare Farbwerte nach dem Dekodieren und prüft identische Mittelspalten bei Rolle, Feldern und Zierlinie.
