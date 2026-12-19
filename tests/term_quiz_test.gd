extends GdUnitTestSuite
## Fachbegriffe als Multiple Choice (TermQuiz, ADR 0035) — mit erfundenen Begriffen.


func _term(id: String, topic: String, wrong: Array = []) -> Dictionary:
	return {"id": "term.zz.%s" % id, "term": "Begriff %s" % id,
			"definition": "Beschreibung %s" % id, "wrong_definitions": wrong, "topic": topic}


func _terms() -> Array:
	return [_term("a", "t1", ["Falsch a1", "Falsch a2", "Falsch a3"]), _term("b", "t1"),
			_term("c", "t2"), _term("d", "t2"), _term("e", "t2")]


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng


func test_each_term_asks_both_ways() -> void:
	var ids := TermQuiz.questions(_terms()).map(func(q): return q["learnable_id"])
	assert_int(ids.size()).is_equal(10)
	assert_array(ids).contains(["term:term_to_def:term.zz.a", "term:def_to_term:term.zz.a"])


func test_own_wrong_definitions_come_first() -> void:
	var terms := _terms()
	var out := TermQuiz.distractors(terms[0], TermQuiz.TERM_TO_DEF, terms, _rng())
	assert_array(out.slice(0, 3)).contains_exactly_in_any_order(
			["Falsch a1", "Falsch a2", "Falsch a3"])
	assert_array(out).not_contains(["Beschreibung a"])


func test_same_topic_before_the_rest() -> void:
	var terms := _terms()
	var out := TermQuiz.distractors(terms[1], TermQuiz.DEF_TO_TERM, terms, _rng())
	assert_str(str(out[0])).is_equal("Begriff a")
	assert_int(out.size()).is_equal(4)


## Begriff → Beschreibung nimmt nie die falschen Beschreibungen eines anderen Begriffs.
func test_wrong_definitions_stay_with_their_term() -> void:
	var terms := _terms()
	var out := TermQuiz.distractors(terms[2], TermQuiz.TERM_TO_DEF, terms, _rng())
	assert_array(out).not_contains(["Falsch a1", "Falsch a2", "Falsch a3"])


func test_no_duplicate_cards() -> void:
	var terms := [_term("a", "t1", ["Beschreibung b", "beschreibung B ", "Beschreibung a"]),
			_term("b", "t1"), _term("c", "t1")]
	var out := TermQuiz.distractors(terms[0], TermQuiz.TERM_TO_DEF, terms, _rng())
	assert_array(out).contains_exactly_in_any_order(["Beschreibung b", "Beschreibung c"])


func test_question_has_four_cards_with_the_answer() -> void:
	var terms := _terms()
	for seed_value in 20:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var q := TermQuiz.question(terms[3], TermQuiz.DEF_TO_TERM, terms, rng)
		assert_int((q["options"] as Array).size()).is_equal(4)
		assert_str(str(q["options"][int(q["answer"])])).is_equal("Begriff d")
		assert_str(str(q["prompt"])).is_equal("Beschreibung d")


## Die Welle nimmt die Reihenfolge der Auswahl, wie sie kommt, je Begriff die erste Frage.
func test_a_wave_follows_the_order_and_asks_each_term_once() -> void:
	var ordered := TermQuiz.questions(_terms())
	ordered.reverse()
	var wave := TermQuiz.pick_wave(ordered, {}, 3)
	assert_array(wave).is_equal([ordered[0], ordered[2], ordered[4]])


func test_a_wave_is_no_larger_than_the_terms() -> void:
	assert_int(TermQuiz.pick_wave(TermQuiz.questions(_terms()), {}, 8).size()).is_equal(5)


## Was die Welle schon hatte, kommt nicht wieder, auch nicht in der anderen Richtung.
func test_used_questions_and_their_terms_are_not_asked_again() -> void:
	var pool := TermQuiz.questions(_terms())
	var used := {}
	for q: Dictionary in pool:
		if q["direction"] == TermQuiz.TERM_TO_DEF and str(q["term"]["id"]) in ["term.zz.a", "term.zz.b"]:
			used[q["learnable_id"]] = true
	var wave := TermQuiz.pick_wave(pool, used, 8)
	var terms: Array = wave.map(func(q): return str(q["term"]["id"]))
	assert_array(terms).not_contains(["term.zz.a", "term.zz.b"])
	assert_int(wave.size()).is_equal(3)


func test_scenarios_add_a_third_question() -> void:
	var terms := _terms()
	terms[0]["scenarios"] = ["Fall eins", " ", "Fall zwei"]
	var ids := TermQuiz.questions(terms).map(func(q): return q["learnable_id"])
	assert_int(ids.size()).is_equal(11)
	assert_array(ids).contains(["term:scenario_to_term:term.zz.a"])
	assert_array(ids).not_contains(["term:scenario_to_term:term.zz.b"])


func test_scenario_question_shows_one_case_and_asks_the_term() -> void:
	var terms := _terms()
	terms[0]["scenarios"] = ["Fall eins", "Fall zwei"]
	var seen := {}
	for seed_value in 20:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var q := TermQuiz.question(terms[0], TermQuiz.SCENARIO_TO_TERM, terms, rng)
		seen[q["prompt"]] = true
		assert_str(str(q["options"][int(q["answer"])])).is_equal("Begriff a")
		assert_array(q["options"]).not_contains(["Falsch a1"])
	assert_array(seen.keys()).contains_exactly_in_any_order(["Fall eins", "Fall zwei"])


## Ein Begriff mit Fallbeispielen ist erst mit ihnen gemeistert, einer ohne mit beiden
## Richtungen; leere Fallbeispiele zählen nicht.
func test_counts_need_scenarios_where_a_term_has_them() -> void:
	var terms := _terms()
	terms[0]["scenarios"] = ["Fall eins"]
	terms[1]["scenarios"] = [" "]
	var both_ways := func(id: String) -> bool: return not id.begins_with("term:scenario")
	assert_dict(TermQuiz.counts(terms, both_ways)).is_equal({"done": 4, "total": 5})
	assert_dict(TermQuiz.counts(terms, func(_id: String) -> bool: return true)) \
			.is_equal({"done": 5, "total": 5})
	var one_way := func(id: String) -> bool: return not id.begins_with("term:def_to_term")
	assert_dict(TermQuiz.counts(terms, one_way)).is_equal({"done": 0, "total": 5})


## Angefangen ist ein Begriff, der schon gefragt, aber nicht gemeistert ist.
func test_counts_started_terms_only_with_has_seen() -> void:
	var terms := _terms()
	var term_id := str(terms[0]["id"])
	var mastered := func(id: String) -> bool: return id.ends_with(str(terms[1]["id"]))
	var seen := func(id: String) -> bool: return id == TermQuiz.learnable_id(TermQuiz.TERM_TO_DEF, term_id) \
			or id.ends_with(str(terms[1]["id"]))
	assert_dict(TermQuiz.counts(terms, mastered, seen)) \
			.is_equal({"done": 1, "total": 5, "started": 1})
	assert_bool(TermQuiz.counts(terms, mastered).has("started")).is_false()


func test_confused_terms_come_first_when_asking_the_term() -> void:
	var terms := _terms()
	terms[0]["confused_with"] = ["term.zz.d", "term.zz.e", "term.zz.fehlt"]
	for direction in [TermQuiz.DEF_TO_TERM, TermQuiz.SCENARIO_TO_TERM]:
		var out := TermQuiz.distractors(terms[0], direction, terms, _rng())
		assert_array(out.slice(0, 2)).contains_exactly_in_any_order(["Begriff d", "Begriff e"])
	var defs := TermQuiz.distractors(terms[0], TermQuiz.TERM_TO_DEF, terms, _rng())
	assert_array(defs.slice(0, 3)).contains_exactly_in_any_order(
			["Falsch a1", "Falsch a2", "Falsch a3"])
