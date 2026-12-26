class_name UnitCutscene
extends RefCounted
## Die Cutscene als Belohnung für eine ganz gemeisterte Unit (ADR 0044). Welche Unit eine hat,
## steht in map.json (`cutscenes`: Unit -> {scene, title}); gesehen ist sie mit dem Erfolg der Unit.

const DIR := "res://scenes/cutscenes"
const SET_DIR := "res://scenes/cutscenes/sets"
## Ab diesem gemeisterten Anteil kann ein Lauf die Unit voll machen.
const NEAR_SHARE := 0.75
## Titel des Erfolgs einer Unit ohne eigenen `title`.
const DEFAULT_TITLE := "Alles nach Plan"

static var _all: Array = []
## ContentRegistry.generation, zu der `_all` gehört.
static var _generation := -1


## Die Cutscenes der Bücher im Regal: [{book, unit, id, title}].
static func all() -> Array:
	if _generation != ContentRegistry.generation:
		_generation = ContentRegistry.generation
		_all = []
		for book in ContentRegistry.shelf_books():
			var block: Variant = MapLayout.data(book).get("cutscenes", {})
			if block is Dictionary:
				for unit: String in block:
					var id := id_for(book, int(unit))
					if not id.is_empty():
						_all.append({"book": book, "unit": int(unit), "id": id,
								"title": title_in(block, int(unit))})
	return _all


## Der Name der Cutscene einer Unit, leer ohne Eintrag oder ohne Szene in dieser Version.
static func id_for(book: String, unit: int) -> String:
	var id := id_in(MapLayout.data(book).get("cutscenes", {}), unit)
	return id if not id.is_empty() and ResourceLoader.exists(scene_path(id)) else ""


## Der Name aus einem `cutscenes`-Block.
static func id_in(cutscenes: Variant, unit: int) -> String:
	return str(_entry_in(cutscenes, unit).get("scene", ""))


## Der Titel des Erfolgs aus einem `cutscenes`-Block.
static func title_in(cutscenes: Variant, unit: int) -> String:
	return str(_entry_in(cutscenes, unit).get("title", DEFAULT_TITLE))


static func _entry_in(cutscenes: Variant, unit: int) -> Dictionary:
	var entry: Variant = (cutscenes as Dictionary).get(str(unit)) if cutscenes is Dictionary else null
	return entry if entry is Dictionary else {}


static func scene_path(id: String) -> String:
	return "%s/%s.tscn" % [DIR, id]


## Die Kulisse zum Thema der Unit, leer, wenn es keine gibt: dann gilt die der Cutscene.
static func scenery_path(book: String, unit: int) -> String:
	var path := "%s/%s.tscn" % [SET_DIR, BattleTheme.name_for(book, unit)]
	return path if ResourceLoader.exists(path) else ""


## Ist die Unit zu 100 % gemeistert? `group` wie bei FortressTier.unit_tiers.
static func is_complete(group: Dictionary) -> bool:
	var total := int(group.get("total", 0))
	return total > 0 and int(group.get("done", 0)) >= total


## Ist die Unit so weit, dass ein Lauf sie voll machen kann?
static func is_near(group: Dictionary) -> bool:
	var total := int(group.get("total", 0))
	return total > 0 and float(group.get("done", 0)) / total >= NEAR_SHARE


## Hat die Unit eine Cutscene, die noch niemand gesehen hat, und ist sie ganz gemeistert?
static func is_due(book: String, unit: int) -> bool:
	return _is_unseen(book, unit) and is_complete(_group(book, unit))


## Bietet die Gebietskarte die Cutscene der Unit zum Abspielen an? Im Debug-Build (`debug`)
## auch, bevor sie jemand gesehen hat.
static func is_offered(book: String, unit: int, debug: bool) -> bool:
	return not id_for(book, unit).is_empty() and (debug or AchievementBook.cutscene_seen(book, unit))


## Könnte ihre Cutscene in einem Lauf beginnen, der jetzt startet?
static func may_come(book: String, unit: int) -> bool:
	return _is_unseen(book, unit) and is_near(_group(book, unit))


static func _is_unseen(book: String, unit: int) -> bool:
	return not id_for(book, unit).is_empty() and not AchievementBook.cutscene_seen(book, unit)


static func _group(book: String, unit: int) -> Dictionary:
	var units := FortressTier.with_term_units(
			FortressTier.unit_tiers(ContentRegistry.lexemes.values(), PlayerProgress.mastered_lexemes()),
			ContentRegistry.terms_by_unit(), PlayerProgress.is_mastered)
	return units.get("%s/%d" % [book, unit], {})
