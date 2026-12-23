class_name UnitCutscene
extends RefCounted
## Die Cutscene als Belohnung für eine ganz gemeisterte Unit (ADR 0044). Welche Unit eine hat,
## steht in map.json (`cutscenes`: Unit -> Name); gesehen merkt sich `AchievementBook`.

const DIR := "res://scenes/cutscenes"
const SET_DIR := "res://scenes/cutscenes/sets"


## Der Name der Cutscene einer Unit, leer ohne Eintrag oder ohne Szene in dieser Version.
static func id_for(book: String, unit: int) -> String:
	var id := id_in(MapLayout.data(book).get("cutscenes", {}), unit)
	return id if not id.is_empty() and ResourceLoader.exists(scene_path(id)) else ""


## Der Name aus einem `cutscenes`-Block.
static func id_in(cutscenes: Variant, unit: int) -> String:
	return str((cutscenes as Dictionary).get(str(unit), "")) if cutscenes is Dictionary else ""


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


## Hat die Unit eine Cutscene, die noch niemand gesehen hat, und ist sie ganz gemeistert?
static func is_due(book: String, unit: int) -> bool:
	if id_for(book, unit).is_empty() or AchievementBook.cutscene_seen(book, unit):
		return false
	var units := FortressTier.with_term_units(
			FortressTier.unit_tiers(ContentRegistry.lexemes.values(), PlayerProgress.mastered_lexemes()),
			ContentRegistry.terms_by_unit(), PlayerProgress.is_mastered)
	return is_complete(units.get("%s/%d" % [book, unit], {}))
