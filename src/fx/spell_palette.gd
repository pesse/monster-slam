class_name SpellPalette
extends RefCounted
## Farben der Zauber für Effekt und Anzeige (ADR 0014).

## Die Farbe je Wirkung — dieselbe wie der Schein im Icon (assets/ui/spells/).
const COLORS := {
	"reveal_alts": Color(0.72, 0.45, 1.0),
	"reveal_initial": Color(1.0, 0.78, 0.35),
	"recall": Color(0.3, 0.92, 0.85),
	"weaken": Color(1.0, 0.4, 0.8),
	"block": Color(0.95, 0.88, 0.62),
	"slow": Color(0.55, 0.85, 0.2),
	"freeze": Color(0.62, 0.86, 1.0),
	"strike": Color(0.6, 0.78, 1.0),
	"heal": Color(1.0, 0.35, 0.4),
	"frenzy": Color(1.0, 0.45, 0.1),
	"armor": Color(0.85, 0.9, 1.0),
}
