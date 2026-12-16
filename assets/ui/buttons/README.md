# Rahmen für Knöpfe, Eingabefelder, Auswahlleisten und Kästchen

9-Slice-Rahmen aller gerahmten Knöpfe (`FrameButton`, `FrameButtonGold` im Theme); Rahmen je 112 × 101 px.

| Datei | Verwendung |
| --- | --- |
| `frame_steel.webp` | normal, gesperrt, Eingabefeld |
| `frame_gold.webp` | hover, gedrückt, Gold-Variante, Eingabefeld mit Fokus |
| `frame_focus.webp` | Fokusring, liegt über dem Rahmen |
| `check_*.webp` | 32 × 32, Symbole für CheckBox, PopupMenu und Tree: aus, an, teilweise; aus und an auch gesperrt |
| `surface_steel.webp`, `surface_gold.webp` | 1024 × 1024, nahtlose Steinfläche unter dem Rahmen, nie gestreckt |
| `cracks_steel.webp`, `cracks_gold.webp` | Atlas der zehn Rissmotive mit Alpha |
| `cracks_steel.tres`, `cracks_gold.tres` | `CrackSet`: Lage und Art der Motive im Atlas |
| `sources/surface_plain.png` | Vorlage beider Flächen: `surface_stone.png` ohne Risse |
| `sources/surface_stone.png` | Ausgangskachel (Codex-Bildwerkzeug, Rohbild `surface-generated.png`) |
| `sources/crack_01.png` … `crack_10.png` | Rissmotive auf Grau 128: dunkler ist Furche, heller ist Lichtkante (Rohbögen `cracks-generated-*.png`) |

Slices L / O / R / U: 42 / 35 / 42 / 38, gezeichnet mit `FrameStyle` und `scale = 0.5`.
Erzeugt aus `../main_menu/buttons/` mit `tools/godot.sh -s res://src/dev/button_frames.gd`.
Kommt ein Atlas neu dazu: danach `tools/godot.sh --import` und den Generator noch einmal.

## Prompt der Steinfläche

> Erzeuge eine einzige nahtlos wiederholbare quadratische 1024 × 1024 RGB-Schiefertextur für die Innenfläche eines Spielknopfs. Der angehängte 860 × 130 px große Ausschnitt ist die direkte Materialvorlage, auch für den Kontrast und die Größenverhältnisse. Matte gemalte, wolkige Schieferstruktur mit feiner Körnung und deutlich erkennbaren, schrägen, überlappenden Facetten. Jede Facette misst ungefähr ein Achtel bis ein Viertel der Bildbreite (120–250 px), mit klaren, aber weichen Helligkeitsstufen. Flächenfarben sRGB ca. (26,33,50) bis (46,56,80), mittlere Farbe um (34,42,61). Verteile neun einzelne Haarrisse unregelmäßig und gleichmäßig bis in alle Bereiche, mit gestaffelten Höhen, damit ein 600 × 100 px großer Ausschnitt möglichst einen Riss trifft. Größenverhältnis ist entscheidend: Die meisten sichtbaren Risse messen von Spitze zu Spitze nur etwa 6–12 Prozent der quadratischen Bildbreite (60–120 px). Der längste sichtbare Riss misst höchstens 15 Prozent der Bildbreite (150 px). Jeder Riss endet nach kurzer Strecke vollständig in der Fläche, mit freier Schieferfläche zwischen den Rissen. Risse variieren in Länge und Richtung, einige verzweigen sich kurz. Zeichne sie ein bis zwei Pixel breit, mit feiner dunkler Schattenkante und kleinen, deutlich hellblauen Splittern bis sRGB (130,150,195), wie im Referenzausschnitt. Fülle das Bild bis an alle Ränder in direkter Draufsicht. Gegenüberliegende Ränder gehen horizontal und vertikal nahtlos und ohne Spiegelung ineinander über. Keine Vignette, kein Lichtverlauf, kein Glanzfleck, kein Rahmen, keine sichtbare Kante, keine Schrift, keine Symbole, kein Foto, keine 3D-Perspektive. Gib nur die einzelne Kachel aus.

## Prompts der Risse

**Bogen 01**

> Create a production sprite sheet for a painted fantasy stone crack overlay. Use the attached blue slate button interior ONLY as a reference for the anatomy of its fissures. The actual output is entirely neutral grayscale on absolutely flat RGB (128,128,128) gray. NO stone texture, no background relief, no noise, no gradients in the background, no grid lines, no borders, no labels. Landscape sheet, precisely six clearly separated cells in a regular 2 columns by 3 rows grid, generous blank midgray gutters. Exactly one isolated motif centered in each cell, all motifs wide and shallow, full silhouettes visible with plenty of gray around them. Row 1 left: a very long shallow diagonal fracture from lower left to upper right, one short side branch. Row 1 right: a long more strongly inclined diagonal fracture from upper left toward lower right, two short side branches. Row 2 left: a long diagonal with a pronounced natural bend, asymmetric staggered segments and three short side cracks. Row 2 right: a medium irregular asymmetric fissure with two staggered branches at interior junctions, all tips tapering. Row 3 left: a medium off-center fork with three short unequal branches emanating from a short rugged fissure, all tips tapering, flatter than a Y symbol. Row 3 right: a very long almost horizontal fracture with subtle bends, both ends tapering. For each fissure paint a fine charcoal to near-black crevice, a closely adjacent vivid pale gray to near-white chipped lip, plus a few small irregular sharp bright flakes directly on the lip. Strongly legible at half size. Primary line about 4–7 px thick when artwork is fitted to a game sprite 320–512 px wide, branches 2–3 px. Abrupt chipped edges and finely tapered ends, genuine fractured material, no lightning icons, no trees, no spiderwebs. Exact ordering and six motifs.

**Bogen 02**

> Paint a grayscale sprite sheet of exactly four isolated stone damage decals, in precisely two equal columns and two equal rows on completely flat neutral midgray RGB (128,128,128). Use the attached blue slate button interior as a reference for the sharp break and paired dark-and-light lips only. No stone field, no texture outside the marks, no background gradient, no labels or grid lines. Leave generous untouched gray gutters between motifs and around the outer edges. Top left and top right are DIFFERENT shallow, horizontally spread top-edge chips: each chip is shaped like a short near-flat chipped ledge with a ragged charcoal scoop beneath, an irregular bright rim, and respectively two and three short narrow cracks that hang down from the chip and taper. The chip starts at the top of its OWN motif with the downward branches entirely below its flat ledge. Top left is asymmetric and broad; top right is smaller, more pointed and has a stepped lip. Bottom left and bottom right are DIFFERENT tiny individual natural fissures, fully isolated, each with a single small bright angular flake on one lip and a short dark ragged tapered crack. Bottom left descends gently diagonally; bottom right is kinked and climbs more steeply. Paint crisply in gray only: dark grooves approaching RGB (10,10,10), pale highlights approaching RGB (250,250,250). Game scale: main stroke 4–7 px wide at final motif widths of 160–256 px, branches 2–3 px. Natural chipped stone, strong readable contrast at half size. No symbols or graphic outlines.
