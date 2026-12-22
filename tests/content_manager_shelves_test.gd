extends GdUnitTestSuite
## Ordnung der Inhalte-Seite: Reiter, Sprachwahl und Klassenstufen.
##
## Die Szene wird nicht eingehängt: `_ready` fragte sonst das Verzeichnis beim Server an.

const SCREEN := preload("res://scenes/ui/content_manager.tscn")
const MANAGER := preload("res://src/ui/content_manager.gd")


func _pack(id: String, language := "", grades: Array = [], attention := false) -> PackStatus:
	var entry := {"id": id, "name": id, "version": "v2"}
	if not language.is_empty():
		entry["language"] = language
	if not grades.is_empty():
		entry["grades"] = grades
	# Installiert in älterer Fassung = „Update verfügbar“, das verlangt Aufmerksamkeit.
	var installed := {"version": "v1"} if attention else {"version": "v2"}
	return PackStatus.evaluate(entry, installed, "", {})


func _ids(packs: Array) -> Array:
	return packs.map(func(p: PackStatus): return p.id)


func test_grades_come_from_the_index() -> void:
	var pack := PackStatus.evaluate(
			{"id": "x", "language": "fr", "grades": [9.0, 10.0]}, {}, "", {})
	assert_str(pack.language).is_equal("fr")
	assert_array(pack.grades).is_equal([9, 10])
	assert_str(pack.grade_label()).is_equal("Klasse 9–10")
	assert_str(_pack("y", "en", [6]).grade_label()).is_equal("Klasse 6")
	assert_str(_pack("z").grade_label()).is_empty()


func test_shelves_follow_the_language_order_and_other_comes_last() -> void:
	var packs: Array[PackStatus] = [
		_pack("istqb"), _pack("latein", "la", [6]), _pack("access2", "en", [6]),
		_pack("aplus", "fr", [9, 10]), _pack("unknown", "es", [5]),
	]
	assert_array(MANAGER.shelf_keys(packs)).is_equal(["en", "fr", "la", ""])
	# Eine Sprache, die das Spiel nicht kennt, steht unter „Weitere“.
	assert_str(MANAGER.shelf_of(packs[4])).is_empty()
	assert_str(MANAGER.shelf_label("")).is_equal("Weitere")
	assert_str(MANAGER.shelf_label("fr")).is_equal("Französisch")


func test_the_first_shelf_is_the_one_with_news() -> void:
	var packs: Array[PackStatus] = [
		_pack("access2", "en", [6]), _pack("aplus", "fr", [9, 10], true),
	]
	var keys := MANAGER.shelf_keys(packs)
	assert_str(MANAGER.first_shelf(packs, keys)).is_equal("fr")
	packs[1] = _pack("aplus", "fr", [9, 10])
	assert_str(MANAGER.first_shelf(packs, keys)).is_equal("en")


func test_groups_rise_by_grade_and_keep_the_index_order() -> void:
	var packs := [
		_pack("greenline", "en", [10]), _pack("free"), _pack("access3", "en", [7]),
		_pack("access2", "en", [6]), _pack("extra7", "en", [7]),
	]
	var groups: Array = MANAGER.grade_groups(packs)
	assert_array(groups.map(func(g): return g.label)) \
			.is_equal(["Klasse 6", "Klasse 7", "Klasse 10", ""])
	assert_array(_ids(groups[1].packs)).is_equal(["access3", "extra7"])
	assert_array(_ids(groups[3].packs)).is_equal(["free"])


func test_the_ai_tab_holds_model_and_key() -> void:
	var screen: Control = auto_free(SCREEN.instantiate())
	var ai_page := screen.get_node("%AiPage") as Control
	assert_bool(ai_page.is_ancestor_of(screen.get_node("%Model"))).is_true()
	assert_bool(ai_page.is_ancestor_of(screen.get_node("%KeyInput"))).is_true()
	assert_bool((screen.get_node("%ContentPage") as Control) \
			.is_ancestor_of(screen.get_node("%Packs"))).is_true()
	# Die Seite „Inhalte“ ist beim Öffnen vorn.
	assert_bool((screen.get_node("%ContentTab") as Button).button_pressed).is_true()
	assert_bool(ai_page.visible).is_false()
