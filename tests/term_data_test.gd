extends GdUnitTestSuite
## Die ausgelieferten Fachbegriffe (ADR 0035, docs/ADDING_CONTENT.md „Fachbegriff“). Gelesen
## wird direkt aus dem Submodule, wie in tests/sentence_data_test.gd.

const TOPIC_FIELDS := ["id", "language", "book", "unit", "title", "terms"]
const TERM_FIELDS := ["id", "term", "definition"]
## Höchstlängen (Zeichen): Schild und Karte, siehe docs/ADDING_CONTENT.md.
const MAX_TERM := 45
const MAX_DEFINITION := 220

var _topics: Array = []


func before(do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	_topics = LanguageData.entries("terms")


func _terms() -> Array:
	var out: Array = []
	for topic: Dictionary in _topics:
		for term in topic.get("terms", []):
			out.append(term)
	return out


func test_topics_and_terms_have_their_fields(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	for topic: Dictionary in _topics:
		var id := str(topic.get("id", "?"))
		for field: String in TOPIC_FIELDS:
			assert_bool(topic.has(field)).override_failure_message(
					"'%s': Feld %s fehlt" % [id, field]).is_true()
		assert_str(id).starts_with("topic.%s." % topic.get("book", ""))
	for term: Dictionary in _terms():
		for field: String in TERM_FIELDS:
			assert_bool(str(term.get(field, "")).is_empty()).override_failure_message(
					"'%s': Feld %s fehlt" % [term.get("id", "?"), field]).is_false()


func test_ids_are_unique(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	var seen := {}
	for entry: Dictionary in _topics + _terms():
		var id := str(entry.get("id", ""))
		assert_bool(seen.has(id)).override_failure_message("'%s' doppelt" % id).is_false()
		seen[id] = true


## Weniger als vier Begriffe: in der Richtung Beschreibung → Begriff fehlen falsche Karten.
func test_every_unit_has_four_terms(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	var counts := {}
	for topic: Dictionary in _topics:
		var key := "%s/%d" % [topic.get("book", ""), int(topic.get("unit", 0))]
		counts[key] = int(counts.get(key, 0)) + Array(topic.get("terms", [])).size()
	for key: String in counts:
		assert_int(counts[key]).override_failure_message("%s: nur %d Begriffe" % [key, counts[key]])\
				.is_greater_equal(TermQuiz.CHOICES)


func test_texts_fit_plate_and_card(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	for term: Dictionary in _terms():
		var id := str(term.get("id", "?"))
		assert_int(str(term.get("term", "")).length()).override_failure_message(
				"'%s': Begriff zu lang" % id).is_less_equal(MAX_TERM)
		for text in [term.get("definition", "")] + Array(term.get("wrong_definitions", [])):
			assert_int(str(text).length()).override_failure_message(
					"'%s': Beschreibung zu lang: %s" % [id, text]).is_less_equal(MAX_DEFINITION)


func test_scenarios_fit_and_do_not_name_their_term(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	for term: Dictionary in _terms():
		var id := str(term.get("id", "?"))
		var label := str(term.get("term", "")).to_lower()
		for text in term.get("scenarios", []):
			assert_int(str(text).length()).override_failure_message(
					"'%s': Fallbeispiel zu lang: %s" % [id, text]).is_less_equal(MAX_DEFINITION)
			assert_bool(str(text).to_lower().contains(label)).override_failure_message(
					"'%s': Begriff steht im Fallbeispiel: %s" % [id, text]).is_false()


## `confused_with` nennt andere Begriffe derselben Unit; die falschen Karten kommen nur
## aus ihr (TermQuiz.distractors).
func test_confused_with_names_terms_of_the_same_unit(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	var unit_of := {}
	for topic: Dictionary in _topics:
		for term in topic.get("terms", []):
			unit_of[str(term.get("id", ""))] = "%s/%d" % [topic.get("book", ""),
					int(topic.get("unit", 0))]
	for id: String in unit_of:
		var term := _term_by_id(id)
		for other in term.get("confused_with", []):
			assert_str(str(unit_of.get(str(other), ""))).override_failure_message(
					"'%s': confused_with '%s' nicht in derselben Unit" % [id, other])\
					.is_equal(str(unit_of[id]))
			assert_str(str(other)).override_failure_message(
					"'%s': verwechselt mit sich selbst" % id).is_not_equal(id)


## `text` als wörtliches Muster für RegEx.
static func _escape(text: String) -> String:
	var out := ""
	for c in text:
		out += "\\" + c if c in "\\^$.|?*+()[]{}" else c
	return out


func _term_by_id(id: String) -> Dictionary:
	for term: Dictionary in _terms():
		if str(term.get("id", "")) == id:
			return term
	return {}


## Steht der Begriff als ganzes Wort in seiner Beschreibung, ist die Frage geschenkt
## (Wortteile wie in „Überdeckungselemente“ sind erlaubt); eine falsche Beschreibung gleich
## der richtigen machte zwei Karten richtig.
func test_no_card_gives_itself_away(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	for term: Dictionary in _terms():
		var id := str(term.get("id", "?"))
		var definition := str(term.get("definition", "")).to_lower()
		var whole_word := RegEx.create_from_string("(?<![\\p{L}\\p{N}])%s(?![\\p{L}\\p{N}])"
				% _escape(str(term.get("term", "")).to_lower()))
		assert_bool(whole_word.search(definition) != null)\
				.override_failure_message("'%s': Begriff steht in der Beschreibung" % id).is_false()
		for wrong in term.get("wrong_definitions", []):
			assert_str(str(wrong).strip_edges().to_lower()).override_failure_message(
					"'%s': falsche Beschreibung gleich der richtigen" % id)\
					.is_not_equal(definition.strip_edges())


## Nennt ein Thema Lernziele, trägt jeder seiner Begriffe genau eines aus dieser Tabelle;
## ohne Tabelle trägt keiner eines.
func test_every_term_has_an_objective_from_its_topic(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	for topic: Dictionary in _topics:
		var known: Array = Array(topic.get("objectives", [])).map(
				func(o: Dictionary) -> String: return str(o.get("id", "")))
		for term: Dictionary in topic.get("terms", []):
			if known.is_empty():
				assert_bool(term.has("objective")).override_failure_message(
						"'%s': Lernziel ohne Tabelle am Thema" % term["id"]).is_false()
			else:
				assert_array(known).override_failure_message("'%s': Lernziel '%s' unbekannt" % [
						term["id"], term.get("objective", "")]).contains([term.get("objective", "")])


func test_objectives_are_complete_and_unique(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	var seen := {}
	for topic: Dictionary in _topics:
		var objectives: Array = topic.get("objectives", [])
		if objectives.is_empty():
			continue
		var source: Dictionary = topic.get("source", {})
		assert_str(str(source.get("title", ""))).is_not_empty()
		assert_str(str(source.get("version", ""))).is_not_empty()
		for objective: Dictionary in objectives:
			var id := str(objective.get("id", ""))
			assert_bool(seen.has(id)).override_failure_message("'%s' doppelt" % id).is_false()
			seen[id] = true
			assert_str(id).contains(":")
			assert_array(["K1", "K2", "K3"]).contains([objective.get("level", "")])
			assert_str(str(objective.get("title", ""))).is_not_empty()


## Der CTFL-Lehrplan 4.0.2 hat 64 Lernziele, auch die ohne Begriff stehen in der Tabelle.
## Ein Stand der Sprachdaten ohne Lernziele ist gültig.
func test_the_ctfl_table_is_complete(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	var count := 0
	for topic: Dictionary in _topics:
		if str(topic.get("book", "")) == "istqb" and int(topic.get("unit", 0)) == 1:
			count += Array(topic.get("objectives", [])).size()
	assert_array([0, 64]).contains([count])
