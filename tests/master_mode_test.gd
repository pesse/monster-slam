extends GdUnitTestSuite
## „Meistern“ auf der Gebietskarte: der Pool fragt genau, was den Wörtern des Levels bis zum
## goldenen Ring fehlt, auch die Formen unregelmäßiger Wörter; ohne Fehlendes spielt er alles.
##
## Testlexeme mit `zz-`Ids in einem eigenen Buch. Lernstand nur im Speicher des Autoloads,
## nur für diese Ids, danach wieder entfernt.

const BOOK := "zz-meisterbuch"
const GENERATOR := preload("res://src/battle/wave_generator.gd")
const PROGRESS := preload("res://src/learning/player_progress.gd")
const CHECK_MENU := preload("res://src/ui/check_menu.gd")

const DUCERE := "zz-lex.la.meister.ducere"
const VILLA := "zz-lex.la.meister.villa"
const LEXEMES := {
	DUCERE: {"type": "verb", "unit": 1, "part": 1, "lemma_la": "dūcere", "lemma_de": "führen",
			"irregular": true},
	VILLA: {"type": "noun", "unit": 1, "part": 1, "lemma_la": "villa", "lemma_de": "das Landhaus"},
}
const FORMS := {
	"zz-form.meister.ducere.pres1": [DUCERE, "la_present_1sg", "dūcō"],
	"zz-form.meister.ducere.imp": [DUCERE, "la_imp_sg", "dūc"],
	"zz-form.meister.villa.gen": [VILLA, "la_genitive", "villae"],
	"zz-form.meister.villa.gender": [VILLA, "la_gender", "f"],
}
const SCOPE := [BOOK + "/1"]

## Was dūcere zur Meisterung braucht (ContentRegistry.form_requirements).
const DUCERE_NEEDS := [
	"translate:de_to_la:" + DUCERE, "translate:la_to_de:" + DUCERE,
	"forms:" + DUCERE + ":la_present_1sg", "forms:" + DUCERE + ":la_imp_sg",
]
const VILLA_NEEDS := ["translate:de_to_la:" + VILLA, "translate:la_to_de:" + VILLA]

var _records_set: Array = []


func before_test() -> void:
	for id in LEXEMES:
		var entry: Dictionary = LEXEMES[id].duplicate()
		entry.merge({"id": id, "language": "la", "book": BOOK})
		ContentRegistry.lexemes[id] = entry
	for id in FORMS:
		var f: Array = FORMS[id]
		ContentRegistry.lexeme_forms[id] = {"id": id, "lexeme_id": f[0], "language": "la",
				"form_type": f[1], "value": f[2]}
	_reindex()


func after_test() -> void:
	for id in LEXEMES:
		ContentRegistry.lexemes.erase(id)
	for id in FORMS:
		ContentRegistry.lexeme_forms.erase(id)
	_reindex()
	for id in _records_set:
		PlayerProgress._records.erase(id)
	_records_set.clear()
	RunRequest.want_content(BOOK, [])
	RunRequest.start_expert()


func _reindex() -> void:
	ContentRegistry._index_parts()
	ContentRegistry._index_bonuses()
	ContentRegistry._index_form_requirements()
	ContentRegistry.generation += 1


func _master(ids: Array) -> void:
	for id in ids:
		PlayerProgress._records[id] = {"confidence": 1.0, "attempts": 5, "correct_total": 5,
				"last_seen_at": 1000, "first_seen_at": 900}
		_records_set.append(id)


func _start_level() -> void:
	RunRequest.start_level({"key": "t1", "kind": MapLevel.KIND_PART, "book": BOOK, "unit": 1,
			"part": 1, "scope": SCOPE, "label": "T1"})


func _ids(pool: Dictionary) -> Array:
	return GENERATOR.new()._candidates(pool).map(func(c): return str(c["learnable_id"]))


func test_a_word_misses_what_is_below_the_threshold() -> void:
	var lexeme := {"id": "w", "language": "la"}
	var records := {"translate:de_to_la:w": {"confidence": 0.9},
			"translate:la_to_de:w": {"confidence": 0.5}}
	assert_array(PROGRESS.missing_in(records, lexeme)).contains_exactly(["translate:la_to_de:w"])
	var requirements := {"w": ["translate:de_to_la:w", "translate:la_to_de:w", "forms:w:la_imp_sg"]}
	assert_array(PROGRESS.missing_in(records, lexeme, PROGRESS.MASTERY_CONFIDENCE, requirements)) \
			.contains_exactly(["translate:la_to_de:w", "forms:w:la_imp_sg"])


func test_a_level_misses_the_forms_of_an_irregular_word() -> void:
	assert_array(RunRequest.missing_ids(SCOPE)).contains_exactly_in_any_order(
			DUCERE_NEEDS + VILLA_NEEDS)
	_master(VILLA_NEEDS + DUCERE_NEEDS.slice(0, 3))
	assert_array(RunRequest.missing_ids(SCOPE)).contains_exactly(["forms:" + DUCERE + ":la_imp_sg"])


## Der Imperativ zählt in der Abfragewahl zu seiner Tabelle; „Meistern“ fragt ihn trotzdem.
func test_the_master_pool_asks_exactly_the_missing_tasks() -> void:
	_master(VILLA_NEEDS + DUCERE_NEEDS.slice(0, 3))
	assert_array(_ids({"scope": SCOPE, "content": [GENERATOR.CONTENT_WORDS]})) \
			.not_contains(["forms:" + DUCERE + ":la_imp_sg"])
	_start_level()
	RunRequest.want_content(BOOK, [GENERATOR.CONTENT_MASTER])
	assert_bool(RunRequest.mastering()).is_true()
	var pool := RunRequest.task_pool()
	assert_array(pool["content"]).is_empty()
	assert_array(_ids(pool)).contains_exactly(["forms:" + DUCERE + ":la_imp_sg"])


func test_with_nothing_missing_the_level_plays_everything() -> void:
	_master(VILLA_NEEDS + DUCERE_NEEDS)
	_start_level()
	RunRequest.want_content(BOOK, [GENERATOR.CONTENT_MASTER])
	var pool := RunRequest.task_pool()
	assert_bool(pool.has("learnable_ids")).is_false()
	assert_array(_ids(pool)).contains(VILLA_NEEDS + DUCERE_NEEDS)


func test_master_stands_alone_in_the_menu() -> void:
	var menu: MenuButton = auto_free(CHECK_MENU.new())
	add_child(menu)
	menu.set_options([{"text": "Meistern", "value": "master", "alone": true}, {"heading": ""},
			{"text": "Grundformen", "value": "words"}, {"text": "Präsens", "value": "pres"}])
	menu._on_id_pressed(2)
	menu._on_id_pressed(3)
	assert_array(menu.values()).contains_exactly(["words", "pres"])
	menu._on_id_pressed(0)
	assert_array(menu.values()).contains_exactly(["master"])
	menu._on_id_pressed(3)
	assert_array(menu.values()).contains_exactly(["pres"])
