class_name BookNaming
extends RefCounted
## Wie ein Buch sich und seine Ebenen nennt („Dossier 2 · Partie A“), aus `naming` in
## der map.json des Buchs (MapLayout.data, ADR 0008). Alle Felder optional: `title`, `unit`, `part`,
## `part_glyph` ("letter" zählt A, B, C), `parts_per_unit` (> 0 zählt die Teile über das
## Buch durch), `color` (Einband, "#rrggbb"), `unit_names` (Unit-Nummer -> eigener Name statt
## „<unit> <n>“), `part_names` (Unit-Nummer -> Namen der Teile in ihrer Reihenfolge, z. B.
## ["Intro", "Topic 1"]; ein benannter Teil zeigt auf der Karte die Zahl am Ende seines Namens,
## sonst dessen ersten Buchstaben). Nur die Anzeige; intern bleiben Unit und Teil Zahlen.

const UNIT_WORD := "Unit"
const PART_WORD := "Teil"

static var _cache := {}
## ContentRegistry.generation, zu der `_cache` gehört: ein Karten-Pack bringt `naming` mit.
static var _generation := -1


## Das `naming` eines Buchs, {} ohne Eintrag.
static func of(book: String) -> Dictionary:
	if _generation != ContentRegistry.generation:
		_generation = ContentRegistry.generation
		_cache.clear()
	if not _cache.has(book):
		var naming: Variant = MapLayout.data(book).get("naming", {}) if not book.is_empty() else {}
		_cache[book] = naming if naming is Dictionary else {}
	return _cache[book]


## Der Anzeigename des Buchs aus `title`, leer ohne.
static func title(book: String) -> String:
	return str(of(book).get("title", ""))


## Die Einbandfarbe aus `color`, `fallback` ohne oder bei ungültigem Wert.
static func color(book: String, fallback: Color) -> Color:
	return Color.from_string(str(of(book).get("color", "")), fallback)


## „Dossier 2"
static func unit_label(book: String, unit: int) -> String:
	return unit_label_in(of(book), unit)


## „Partie A"
static func part_label(book: String, unit: int, part: int) -> String:
	return part_label_in(of(book), unit, part)


## „Partie A + B"
static func parts_label(book: String, unit: int, parts: Array) -> String:
	return parts_label_in(of(book), unit, parts)


## „A" — was auf dem Ort der Karte und am Haken der Auswahl steht.
static func part_glyph(book: String, unit: int, part: int) -> String:
	return part_glyph_in(of(book), unit, part)


static func unit_label_in(naming: Dictionary, unit: int) -> String:
	var names: Variant = naming.get("unit_names", {})
	if names is Dictionary and (names as Dictionary).has(str(unit)):
		return str(names[str(unit)])
	return "%s %d" % [str(naming.get("unit", UNIT_WORD)), unit]


static func part_label_in(naming: Dictionary, unit: int, part: int) -> String:
	var name := _part_name(naming, unit, part)
	if not name.is_empty():
		return name
	return "%s %s" % [str(naming.get("part", PART_WORD)), part_glyph_in(naming, unit, part)]


static func parts_label_in(naming: Dictionary, unit: int, parts: Array) -> String:
	if parts.any(func(p): return not _part_name(naming, unit, int(p)).is_empty()):
		return " + ".join(parts.map(func(p): return part_label_in(naming, unit, int(p))))
	var glyphs: Array = parts.map(func(p): return part_glyph_in(naming, unit, int(p)))
	return "%s %s" % [str(naming.get("part", PART_WORD)), " + ".join(glyphs)]


static func part_glyph_in(naming: Dictionary, unit: int, part: int) -> String:
	var name := _part_name(naming, unit, part)
	if not name.is_empty():
		var last := name.get_slice(" ", name.get_slice_count(" ") - 1)
		return last if last.is_valid_int() else name.left(1)
	if str(naming.get("part_glyph", "")) == "letter" and part >= 1 and part <= 26:
		return String.chr(64 + part)   # 1 -> "A"
	var per_unit := int(naming.get("parts_per_unit", 0))
	return str(part + (unit - 1) * per_unit if per_unit > 0 else part)


## Der Name des Teils aus `part_names`, leer ohne.
static func _part_name(naming: Dictionary, unit: int, part: int) -> String:
	var all_names: Variant = naming.get("part_names", {})
	if not all_names is Dictionary:
		return ""
	var names: Variant = (all_names as Dictionary).get(str(unit), [])
	if not names is Array or part < 1 or part > (names as Array).size():
		return ""
	return str(names[part - 1])
