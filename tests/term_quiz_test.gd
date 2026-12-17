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


func test_a_wave_asks_each_term_once() -> void:
	var pool := TermQuiz.questions(_terms())
	var unseen := func(_id: String) -> float: return -1.0
	for seed_value in 10:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var wave := TermQuiz.pick_wave(pool, {}, 5, unseen, rng)
		var ids := wave.map(func(q): return q["term"]["id"])
		assert_int(wave.size()).is_equal(5)
		for id in ids:
			assert_int(ids.count(id)).is_equal(1)


## Was die Welle schon hatte, kommt nicht wieder, auch nicht in der anderen Richtung.
func test_used_questions_and_their_terms_are_not_asked_again() -> void:
	var pool := TermQuiz.questions(_terms())
	var used := {}
	for q: Dictionary in pool:
		if q["direction"] == TermQuiz.TERM_TO_DEF and str(q["term"]["id"]) in ["term.zz.a", "term.zz.b"]:
			used[q["learnable_id"]] = true
	for seed_value in 10:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var wave := TermQuiz.pick_wave(pool, used, 8, func(_id: String) -> float: return -1.0, rng)
		var terms: Array = wave.map(func(q): return str(q["term"]["id"]))
		assert_array(terms).not_contains(["term.zz.a", "term.zz.b"])
		assert_int(wave.size()).is_equal(3)


## Über den Lauf zieht jede Welle aus dem ganzen Pool: was dran war, kommt wieder.
func test_every_wave_draws_from_the_whole_pool() -> void:
	var pool := TermQuiz.questions(_terms())
	var seen := {}
	for seed_value in 30:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for q in TermQuiz.pick_wave(pool, {}, 5, func(_id: String) -> float: return -1.0, rng):
			seen[str(q["learnable_id"])] = true
	assert_int(seen.size()).is_equal(pool.size())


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


func test_confused_terms_come_first_when_asking_the_term() -> void:
	var terms := _terms()
	terms[0]["confused_with"] = ["term.zz.d", "term.zz.e", "term.zz.fehlt"]
	for direction in [TermQuiz.DEF_TO_TERM, TermQuiz.SCENARIO_TO_TERM]:
		var out := TermQuiz.distractors(terms[0], direction, terms, _rng())
		assert_array(out.slice(0, 2)).contains_exactly_in_any_order(["Begriff d", "Begriff e"])
	var defs := TermQuiz.distractors(terms[0], TermQuiz.TERM_TO_DEF, terms, _rng())
	assert_array(defs.slice(0, 3)).contains_exactly_in_any_order(
			["Falsch a1", "Falsch a2", "Falsch a3"])


func test_weight_follows_need() -> void:
	assert_float(TermQuiz.weight(-1.0)).is_equal(1.0)
	assert_float(TermQuiz.weight(0.3)).is_equal_approx(0.7, 0.0001)
	assert_float(TermQuiz.weight(1.0)).is_equal(TermQuiz.MIN_WEIGHT)
