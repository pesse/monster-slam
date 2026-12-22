extends GdUnitTestSuite
## Französische Endungen und Formen im Aufgabenpool (ADR 0032, Nachtrag 2): ein regelmäßiges
## -er-Verb trägt das Präsens, ein Verb mit ausgeschriebenem Präsens nicht, und die
## Abfragewahl trennt Vokabeln, Präsens und Passé composé.
##
## Testlexeme mit `zz-`Ids in einem eigenen Buch, danach wieder entfernt.

const BOOK := "zz-frbuch"
const GENERATOR := preload("res://src/battle/wave_generator.gd")

const LEXEMES := {
	"zz-lex.fr.end.parler": {"lemma_fr": "parler (à qn)", "lemma_de": "sprechen"},
	"zz-lex.fr.end.tomber": {"lemma_fr": "tomber", "lemma_de": "fallen", "irregular": true},
	"zz-lex.fr.end.suivre": {"lemma_fr": "suivre qn", "lemma_de": "folgen", "irregular": true},
}
const FORMS := {
	"zz-form.tomber.pc": ["zz-lex.fr.end.tomber", "fr_passe_compose", "je suis tombé"],
	"zz-form.suivre.1sg": ["zz-lex.fr.end.suivre", "fr_pres_1sg", "je suis"],
	"zz-form.suivre.1pl": ["zz-lex.fr.end.suivre", "fr_pres_1pl", "nous suivons"],
}
const DEFINITIONS := {
	"zz-def.translate.de_fr": {"task_type": "translate", "direction": "de_to_fr", "allowed_types": ["*"]},
	"zz-def.conj.fr_pres_1sg": {"task_type": "conjugation", "direction": "fr", "requires_form": "fr_pres_1sg", "allowed_types": ["verb"]},
	"zz-def.conj.fr_pres_1pl": {"task_type": "conjugation", "direction": "fr", "requires_form": "fr_pres_1pl", "allowed_types": ["verb"]},
	"zz-def.conj.fr_passe_compose": {"task_type": "conjugation", "direction": "fr", "requires_form": "fr_passe_compose", "allowed_types": ["verb"]},
	"zz-def.ending.fr_pres": {"task_type": "ending", "direction": "fr", "ending_table": "pres", "allowed_types": ["verb"]},
}
const SCOPE := [BOOK + "/1/1"]

var _saved_definitions := {}


func before_test() -> void:
	for id in LEXEMES:
		var entry: Dictionary = LEXEMES[id].duplicate()
		entry.merge({"id": id, "language": "fr", "book": BOOK, "type": "verb", "unit": 1, "part": 1})
		ContentRegistry.lexemes[id] = entry
	for id in FORMS:
		var f: Array = FORMS[id]
		ContentRegistry.lexeme_forms[id] = {"id": id, "lexeme_id": f[0], "language": "fr",
				"form_type": f[1], "value": f[2]}
	_saved_definitions = ContentRegistry.task_definitions.duplicate()
	ContentRegistry.task_definitions.clear()
	for id in DEFINITIONS:
		var definition: Dictionary = DEFINITIONS[id].duplicate()
		definition.merge({"id": id, "language": "fr", "difficulty": 2})
		ContentRegistry.task_definitions[id] = definition
	_reindex()


func after_test() -> void:
	for id in LEXEMES:
		ContentRegistry.lexemes.erase(id)
	for id in FORMS:
		ContentRegistry.lexeme_forms.erase(id)
	ContentRegistry.task_definitions.clear()
	ContentRegistry.task_definitions.merge(_saved_definitions)
	_reindex()


func _reindex() -> void:
	ContentRegistry._index_parts()
	ContentRegistry._index_bonuses()
	ContentRegistry.generation += 1


func _candidates(pool: Dictionary) -> Array:
	return GENERATOR.new()._candidates(pool)


func _endings(pool: Dictionary) -> Array:
	return _candidates(pool).filter(func(c): return GENERATOR.is_ending(c))


## parler und tomber tragen das Präsens, suivre hat es ausgeschrieben.
func test_regular_verbs_carry_the_present() -> void:
	var units := {}
	for c in _endings({"scope": SCOPE}):
		units[Endings.unit_of(c["learnable_id"])] = true
		assert_str(c["extra"]["carrier_id"]).is_not_equal("zz-lex.fr.end.suivre")
	assert_array(units.keys()).contains(["pres.er.1sg", "pres.er.3pl"])
	assert_int(units.size()).is_equal(6)


func test_the_task_shows_the_verb_and_the_person() -> void:
	var resolver := TaskResolver.new()
	resolver.scope = SCOPE
	# Das Trägerwort wird gezogen; parler kommt in 40 Versuchen so gut wie sicher.
	for _i in 40:
		for c in _endings({"scope": SCOPE}):
			if Endings.unit_of(c["learnable_id"]) == "pres.er.1pl" \
					and c["extra"]["carrier_id"] == "zz-lex.fr.end.parler":
				var task := resolver.resolve(c["definition"], c["source"], c["extra"])
				assert_str(task["prompt"]).is_equal("parler (à qn) → Präsens, nous")
				assert_array(task["accepted_answers"]).is_equal(["nous parlons", "parlons"])
				assert_str(task["learnable_id"]).is_equal("ending:fr:pres.er.1pl")
				assert_str(resolver.describe_learnable(task["learnable_id"])) \
						.is_equal("Endung -er-Verben: Präsens, nous")
				return
	fail("parler nie als Träger von pres.er.1pl gezogen")


func test_the_form_parts_of_french_and_english() -> void:
	var def := func(language: String, form_type: String) -> Dictionary:
		return {"language": language, "task_type": "conjugation", "requires_form": form_type}
	assert_str(GENERATOR.content_of(def.call("fr", "fr_pres_3pl"))).is_equal("pres")
	assert_str(GENERATOR.content_of(def.call("fr", "fr_passe_compose"))).is_equal("passe_compose")
	assert_str(GENERATOR.content_of(def.call("fr", "fr_conditionnel"))).is_equal("conditionnel")
	assert_str(GENERATOR.content_of({"task_type": "conjugation", "requires_form": "past_simple"})) \
			.is_equal("past_simple")
	assert_str(GENERATOR.content_of({"task_type": "translate"})).is_equal(GENERATOR.CONTENT_WORDS)
	assert_str(GENERATOR.content_of({"language": "fr", "task_type": "ending",
			"ending_table": "pres"})).is_equal("pres")


## Präsens allein: die ausgeschriebenen Formen von suivre und die Endungen, sonst nichts.
func test_a_level_asks_only_the_present() -> void:
	var picked := _candidates({"scope": SCOPE, "content": ["pres"]})
	assert_array(picked).is_not_empty()
	var kinds := {}
	for c in picked:
		assert_str(GENERATOR.content_of_candidate(c)).is_equal("pres")
		kinds[str(c["definition"]["task_type"])] = true
	assert_array(kinds.keys()).contains_exactly_in_any_order(["conjugation", "ending"])
	var pc := _candidates({"scope": SCOPE, "content": ["passe_compose"]})
	assert_int(pc.size()).is_equal(1)


func test_the_level_knows_which_parts_it_has() -> void:
	var present := GENERATOR.new().content_present({"scope": SCOPE, "content": ["pres"]})
	assert_array(present.keys()).contains_exactly_in_any_order(
			[GENERATOR.CONTENT_WORDS, "pres", "passe_compose"])


func test_the_map_menu_per_language() -> void:
	var area := preload("res://src/ui/area_map.gd")
	var texts := func(language: String) -> Array:
		return area.content_options(language).map(func(o): return o.get("text", "# " + str(o.get("heading"))))
	var minis := ["# Mini-Bosse", "Formen-Boss", "Lückentext-Golem", "Skelett-Champion"]
	assert_array(texts.call("fr")).is_equal(["Meistern", "# ", "Vokabeln", "# Konjugation",
			"Präsens", "Passé composé", "Conditionnel"] + minis)
	assert_array(texts.call("en")).is_equal(["Meistern", "# ", "Vokabeln", "# Verbformen",
			"Simple Past", "Past Participle"] + minis)
	assert_array(texts.call("la")).contains(["Grundformen", "# Deklinationen", "3. Deklination",
			"# Konjugationen", "Plusquamperfekt"])


func test_the_conjugation_sheet_of_french() -> void:
	var present := Endings.present_units(ContentRegistry.lexemes_scoped(SCOPE, []), SCOPE)
	assert_str(Endings.main_language(present)).is_equal("fr")
	var sheet := EndingTable.sheet("fr", "conj", present, func(_id): return -1.0, func(_id): return false)
	assert_array(sheet["columns"].map(func(c): return c["text"])).is_equal(["-er"])
	assert_int(sheet["rows"].size()).is_equal(6)
	assert_str(sheet["rows"][3]["label"]).is_equal("Präsens, nous")
	assert_str(sheet["rows"][3]["cells"][0]["text"]).is_equal("-ons")
	assert_bool(EndingTable.has_present(
			EndingTable.sheet("fr", "decl", present, func(_id): return -1.0, func(_id): return false))) \
			.is_false()


## Der Genitiv-Halbsatz der Legende steht in beiden Szenen und fällt außerhalb von Latein weg.
func test_the_legend_mentions_the_genitive_only_in_latin() -> void:
	for path in ["res://scenes/ui/ending_sheet.tscn", "res://scenes/ui/stats_screen.tscn"]:
		var text := FileAccess.get_file_as_string(path)
		assert_str(text).override_failure_message(path).contains(EndingTable.LATIN_ONLY_LEGEND)
	var scene := "Blass ist: kein Wort trägt sie" + EndingTable.LATIN_ONLY_LEGEND + "."
	assert_str(EndingTable.legend(scene, "la")).is_equal(scene)
	assert_str(EndingTable.legend(scene, "fr")).is_equal("Blass ist: kein Wort trägt sie.")
