extends GdUnitTestSuite
## Fachbegriffe in der Statistik: lesbare Aufgaben, Aufgaben ohne installierten Inhalt und
## der Balken je Unit — mit erfundenen Einträgen, die danach wieder verschwinden.

const STATS_SCREEN := preload("res://src/ui/stats_screen.gd")
const PROGRESS_ROW_SCENE := preload("res://scenes/ui/progress_row.tscn")
const TOPIC := "zz-topic.stats"
const WORD := "zz-lex.stats.big"
const OTHER := "zz-lex.stats.small"


func before_test() -> void:
	ContentRegistry.terms[TOPIC] = {"id": TOPIC, "book": "zz", "unit": 3, "language": "de",
			"title": "Testarten", "terms": [_term("a", "Alpha"), _term("b", "Beta", ["Fall"])]}
	ContentRegistry.lexemes[WORD] = {"id": WORD, "type": "adjective", "lemma_en": "big", "lemma_de": "groß"}
	ContentRegistry.lexemes[OTHER] = {"id": OTHER, "type": "adjective", "lemma_en": "small", "lemma_de": "klein"}
	ContentRegistry.generation += 1


func after_test() -> void:
	ContentRegistry.terms.erase(TOPIC)
	ContentRegistry.lexemes.erase(WORD)
	ContentRegistry.lexemes.erase(OTHER)
	ContentRegistry.generation += 1


func _term(id: String, term_name: String, scenarios: Array = []) -> Dictionary:
	return {"id": "zz-term.%s" % id, "term": term_name, "definition": "Erklärung %s" % id,
			"scenarios": scenarios}


func _book_label(book: String) -> String:
	return book.to_upper()


func _row(id: String, label: String) -> Dictionary:
	return {"id": id, "label": label}


# --- Lesbare Aufgaben -------------------------------------------------------------

func test_a_term_task_names_term_and_direction() -> void:
	var resolver := TaskResolver.new()
	assert_str(resolver.describe_learnable("term:term_to_def:zz-term.a")).is_equal("Alpha → Beschreibung")
	assert_str(resolver.describe_learnable("term:def_to_term:zz-term.a")).is_equal("Beschreibung → Alpha")
	assert_str(resolver.describe_learnable("term:scenario_to_term:zz-term.b")).is_equal("Situation → Beta")


## Jede Aufgabenart hat einen Text ohne ihre Id; ohne installierten Inhalt ist er leer.
@warning_ignore("unused_parameter")
func test_no_task_kind_shows_its_id(id: String, missing: String, test_parameters := [
	["translate:de_to_en:" + WORD, "translate:de_to_en:zz-fehlt"],
	["translate:en_to_de:" + WORD, "translate:en_to_de:zz-fehlt"],
	["opposite:%s:%s" % [WORD, OTHER], "opposite:%s:zz-fehlt" % WORD],
	["synonym:%s:%s" % [WORD, OTHER], "synonym:zz-fehlt:%s" % WORD],
	["confusables:%s:%s" % [WORD, OTHER], "confusables:%s:zz-fehlt" % WORD],
	["conjugation:%s:past_simple" % WORD, "conjugation:zz-fehlt:past_simple"],
	["tense:%s:past_simple" % WORD, "tense:zz-fehlt:past_simple"],
	["forms:%s:past_simple" % WORD, "forms:zz-fehlt:past_simple"],
	["example:%s:1" % WORD, "example:zz-fehlt:1"],
	["ending:la:decl.a.gen_pl", "ending:xx:decl.a.gen_pl"],
	["term:term_to_def:zz-term.a", "term:term_to_def:zz-fehlt"],
	["term:def_to_term:zz-term.a", "term:def_to_term:zz-fehlt"],
	["term:scenario_to_term:zz-term.b", "term:scenario_to_term:zz-fehlt"],
	["term:term_to_def:zz-term.a", "unbekannt:a:b"],
]) -> void:
	var resolver := TaskResolver.new()
	var text := resolver.describe_learnable(id)
	assert_str(text).is_not_empty()
	for part in id.split(":"):
		if part.length() > 2:
			assert_str(text).not_contains(part)
	assert_str(resolver.describe_learnable(missing)).is_empty()


func test_the_card_of_a_term_task_shows_description_and_topic() -> void:
	assert_dict(TaskResolver.learnable_hint("term:def_to_term:zz-term.a")).is_equal(
			{"body": "Erklärung a", "note": "Thema: Testarten"})
	assert_dict(TaskResolver.learnable_hint("translate:de_to_en:" + WORD)).is_empty()
	assert_dict(TaskResolver.learnable_hint("term:def_to_term:zz-fehlt")).is_empty()


## Nach dem Entfernen eines Packs (reload erhöht `generation`) ist der Begriff weg, nach dem
## erneuten Installieren wieder da.
func test_the_term_index_follows_the_installed_packs() -> void:
	assert_str(str(ContentRegistry.term("zz-term.a").get("term", ""))).is_equal("Alpha")
	var topic: Dictionary = ContentRegistry.terms[TOPIC]
	ContentRegistry.terms.erase(TOPIC)
	ContentRegistry.generation += 1
	assert_dict(ContentRegistry.term("zz-term.a")).is_empty()
	ContentRegistry.terms[TOPIC] = topic
	ContentRegistry.generation += 1
	assert_dict(ContentRegistry.term("zz-term.a")).is_not_empty()


func test_tasks_without_content_are_left_out_and_counted() -> void:
	var rows := [_row("x", "Alpha → Beschreibung"), _row("y", ""), _row("z", "")]
	assert_array(STATS_SCREEN.installed_rows(rows)).is_equal([rows[0]])
	assert_str(STATS_SCREEN.missing_line(12)).is_equal("12 Aufgaben aus nicht installierten Inhalten")
	assert_str(STATS_SCREEN.missing_line(1)).is_equal("1 Aufgabe aus nicht installierten Inhalten")
	assert_str(STATS_SCREEN.missing_line(0)).is_empty()


# --- Balken je Unit ----------------------------------------------------------------

func _term_rows(is_mastered: Callable) -> Array:
	return STATS_SCREEN.term_rows({"zz/3": ContentRegistry.terms_of("zz", 3)}, is_mastered, 0, _book_label)


## Balken und Wehrgang rechnen mit derselben Gruppe: Beta fehlt noch die Situation.
func test_the_term_bar_matches_the_rampart() -> void:
	var is_mastered := func(id: String) -> bool: return not id.contains("scenario")
	var row: Dictionary = _term_rows(is_mastered)[0]
	var wall := FortressTier.term_group(ContentRegistry.terms_of("zz", 3), is_mastered)
	assert_int(int(row["done"])).is_equal(1)
	for key in ["done", "total", "tier"]:
		assert_int(int(row[key])).is_equal(int(wall[key]))


func test_a_unit_with_only_terms_has_its_own_bar() -> void:
	var rows := STATS_SCREEN.with_term_rows([], _term_rows(func(_id): return true), {})
	assert_int(rows.size()).is_equal(1)
	assert_str(str(rows[0]["label"])).starts_with("ZZ, ").ends_with("· 🏰 Stufe 4")


## Wörter und Begriffe derselben Unit: zwei Balken, der zweite unter dem ersten. Ist die Unit
## nicht gewählt, fehlen beide.
func test_a_unit_with_words_and_terms_has_two_bars() -> void:
	var terms := _term_rows(func(_id): return false)
	var words := {"key": "zz/3", "label": "ZZ, Unit 3  · 🏰 Stufe 2", "lexemes": []}
	var next := {"key": "zz/4", "label": "ZZ, Unit 4  · 🏰 Stufe 0", "lexemes": []}
	var catalog := {"zz/3": {}, "zz/4": {}}
	var rows := STATS_SCREEN.with_term_rows([words, next], terms, catalog)
	assert_array(rows.map(func(r): return r["label"])).is_equal(
			[words["label"], "Fachbegriffe  · 🏰 Stufe 0", next["label"]])
	assert_array(STATS_SCREEN.with_term_rows([next], terms, catalog)).is_equal([next])


## Ein Bonus hängt an der Wortzeile und kommt durch die Begriffszeile nicht doppelt.
func test_a_bonus_is_not_repeated_under_the_terms() -> void:
	var rows := [{"key": "zz/3", "label": "Wörter"}, {"key": "zz/3", "label": "Begriffe", "terms": []}]
	var out := STATS_SCREEN.with_bonus_rows(rows,
			func(_book, _unit): return [{"key": "bonus:zz/3/0/x", "book": "zz", "unit": 3,
					"part": 0, "topic": "x", "title": "X"}],
			func(_bonus): return [], func(_id): return false, func(_book): return {})
	assert_int(out.filter(func(r): return r.has("bonus")).size()).is_equal(1)


func test_term_lines_show_the_weakest_task_and_sort() -> void:
	var conf := func(id: String) -> float:
		return {"term:term_to_def:zz-term.a": 0.9, "term:def_to_term:zz-term.a": 0.9,
				"term:term_to_def:zz-term.b": 0.9, "term:def_to_term:zz-term.b": 0.5,
				"term:scenario_to_term:zz-term.b": 0.6}.get(id, -1.0)
	var terms := ContentRegistry.terms_of("zz", 3)
	var lines := STATS_SCREEN.term_lines(terms, conf)
	assert_str(str(lines[0]["label"])).is_equal("Alpha")
	assert_str(str(lines[0]["mark"])).is_equal("✓")
	assert_str(str(lines[1]["value"])).is_equal("50 %")
	assert_str(str(lines[1]["mark"])).is_empty()
	assert_array(lines[1]["hint_list"]).is_equal([["✓", "Begriff → Beschreibung", "90 %"],
			["", "Beschreibung → Begriff", "50 %"], ["", "Situation → Begriff", "60 %"]])
	lines = STATS_SCREEN.term_lines(terms, conf, STATS_SCREEN.SortMode.WEAKEST_FIRST)
	assert_str(str(lines[0]["label"])).is_equal("Beta")
	var unseen := STATS_SCREEN.term_lines(terms, func(_id): return -1.0)
	assert_str(str(unseen[0]["value"])).is_equal("noch nicht geübt")


func test_the_bar_speaks_of_terms() -> void:
	var row: ProgressRow = auto_free(PROGRESS_ROW_SCENE.instantiate())
	add_child(row)
	row.setup("ZZ", 1, 2, func(): return [], ProgressRow.Counted.TERMS)
	var hint := Hints.hint_of(row)
	assert_str(str(hint.get("body", ""))).is_equal("1 von 2 Begriffen gemeistert")
	assert_str(str(hint.get("note", ""))).is_equal("Klick zeigt die Begriffe.")
	remove_child(row)


## Die Stufe steht am Ende der Bezeichnung; auch der längste Buchname lässt ihr Platz.
func test_the_tier_fits_behind_the_book_name() -> void:
	var row: ProgressRow = auto_free(PROGRESS_ROW_SCENE.instantiate())
	row.theme = load("res://scenes/ui/ui_theme.tres")
	add_child(row)
	var header := row.get_node("Row/Header") as Button
	row.setup(STATS_SCREEN.tier_label("Gemeinschaftskunde 10, Kapitel 1", 4), 0, 1,
			func(): return [], ProgressRow.Counted.TERMS)
	header.clip_text = false
	assert_float(header.get_minimum_size().x).is_less_equal(header.custom_minimum_size.x)
	remove_child(row)


# --- Lernziel ----------------------------------------------------------------------

func _give_objective(id: String) -> void:
	var topic: Dictionary = ContentRegistry.terms[TOPIC]
	topic["source"] = {"title": "Musterlehrplan", "version": "1.0"}
	topic["objectives"] = [{"id": "zz4:FL-9.9.9", "level": "K2", "title": "Beispielabschnitt"}]
	(topic["terms"][0] as Dictionary)["objective"] = id
	ContentRegistry.generation += 1


func test_the_hint_names_the_objective() -> void:
	_give_objective("zz4:FL-9.9.9")
	assert_str(TaskResolver.learnable_hint("term:term_to_def:zz-term.a")["note"]).is_equal(
			"Thema: Testarten\nLernziel FL-9.9.9 (K2) · Beispielabschnitt · Musterlehrplan 1.0")
	assert_str(TaskResolver.learnable_hint("term:term_to_def:zz-term.b")["note"]).is_equal(
			"Thema: Testarten")


func test_an_unknown_objective_shows_nothing() -> void:
	_give_objective("zz4:FL-0.0.0")
	assert_str(TaskResolver.learnable_hint("term:term_to_def:zz-term.a")["note"]).is_equal(
			"Thema: Testarten")
