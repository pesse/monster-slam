class_name MapSelection
extends RefCounted
## Wo man auf der Karte steht (ADR 0006); statisch über Szenenwechsel, nicht gespeichert.

## Die Bibliothek ist eine Seite des Start-Screens (ProfileMenu.LIBRARY).
const BOOKS_SCENE := "res://scenes/ui/profile_menu.tscn"
const BOOK_SCENE := "res://scenes/ui/book_map.tscn"
const AREA_SCENE := "res://scenes/ui/area_map.tscn"

static var book := ""
static var unit := 0
## Kommt die Gebietskarte gerade aus der Buchkarte? Dann setzt sie deren Zoom fort.
static var zoom_in := false
## Kommt die Buchkarte gerade aus einer Gebietskarte? Dann kommt sie aus dieser Unit heraus.
static var zoom_out := false
## Geht es von der Buchkarte zurück in die Bibliothek? Dann beginnt der Start-Screen dort.
static var to_shelf := false


## Das einzige Ziel ("<book>/<unit>"), wenn es nur ein Buch mit einer Unit gibt, sonst "".
## Dann führt „Spielen“ gleich auf dessen Gebietskarte, ohne Bibliothek und Buchkarte.
static func only_unit() -> String:
	return only_unit_of(ContentRegistry.shelf_books(), func(b: String) -> Array:
		return ContentRegistry.units_for(b) + ContentRegistry.term_units(b))


## Rechnung zu `only_unit`; `units_of` ist (book) -> Units, Doppelte zählen einmal.
static func only_unit_of(books: PackedStringArray, units_of: Callable) -> String:
	if books.size() != 1:
		return ""
	var units := {}
	for unit in units_of.call(books[0]):
		units[int(unit)] = true
	if units.size() != 1:
		return ""
	return "%s/%d" % [books[0], int(units.keys()[0])]


## Öffnet die Gebietskarte von `only_unit()`.
static func to_only_unit(from: Node) -> void:
	var key := only_unit()
	book = key.get_slice("/", 0)
	unit = int(key.get_slice("/", 1))
	to_shelf = false
	zoom_in = false
	zoom_out = false
	from.get_tree().change_scene_to_file(AREA_SCENE)


## „Profil wechseln“ an der Plakette einer Karte: zurück zum Start-Screen auf „Wer spielt?“.
static func to_profile_pick(from: Node) -> void:
	to_shelf = false
	zoom_in = false
	zoom_out = false
	ProfileMenu.intro_done = false
	from.get_tree().change_scene_to_file(BOOKS_SCENE)
