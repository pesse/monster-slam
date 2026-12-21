extends GdUnitTestSuite
## Der Lückentext-Boss (ADR 0041) ohne Kampf: Wahl der Art, Zerlegung, Wahl des Texts, Wertung.

const FORMS := ClozeBoss.KIND_FORMS
const CLOZE := ClozeBoss.KIND_CLOZE


func _gap(lexeme: String, answer: String, form := "") -> Dictionary:
	var gap := {"lexeme_id": lexeme, "hint": lexeme, "answer": answer, "accepted": [answer]}
	if not form.is_empty():
		gap["form"] = form
	return gap


func _cloze(id: String, lexemes: Array) -> Dictionary:
	var text := ""
	var gaps: Array = []
	for i in lexemes.size():
		text += "Wort {%d} und " % i
		gaps.append(_gap(lexemes[i], "a%d" % i))
	return {"id": id, "text": text + "Ende.", "gaps": gaps}


func _candidate(lexeme: String, form := "") -> Dictionary:
	var definition := {"task_type": "conjugation", "requires_form": form} if not form.is_empty() \
			else {"task_type": "translate", "direction": "de_to_en"}
	return {"definition": definition, "source": {"id": lexeme}, "learnable_id": lexeme + form}


func _listing(lexemes: Array) -> Array:
	return lexemes.map(func(id) -> Dictionary: return _candidate(id))


func test_the_kind_never_repeats_while_another_is_possible() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var last := ""
	for i in 50:
		var kind := ClozeBoss.pick_kind([FORMS, CLOZE], last, rng)
		assert_str(kind).is_not_equal(last)
		last = kind


func test_a_kind_repeats_when_it_is_the_only_one() -> void:
	var rng := RandomNumberGenerator.new()
	assert_str(ClozeBoss.pick_kind([FORMS], FORMS, rng)).is_equal(FORMS)
	assert_str(ClozeBoss.pick_kind([], FORMS, rng)).is_empty()


func test_the_first_kind_is_either() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var seen := {}
	for i in 40:
		seen[ClozeBoss.pick_kind([FORMS, CLOZE], "", rng)] = true
	assert_int(seen.size()).is_equal(2)


func test_segments_split_text_and_gaps() -> void:
	var parts := ClozeBoss.segments("I {0} home, {1}.")
	assert_array(parts).is_equal([{"text": "I "}, {"gap": 0}, {"text": " home, "}, {"gap": 1},
			{"text": "."}])


func test_a_valid_text_has_each_gap_once() -> void:
	assert_bool(ClozeBoss.is_valid(_cloze("ok", ["a", "b", "c", "d"]))).is_true()
	var double := _cloze("twice", ["a", "b", "c", "d"])
	double["text"] = str(double["text"]).replace("{3}", "{2}")
	assert_bool(ClozeBoss.is_valid(double)).is_false()
	assert_bool(ClozeBoss.is_valid(_cloze("few", ["a", "b", "c"]))).is_false()
	assert_bool(ClozeBoss.is_valid(_cloze("many", ["a", "b", "c", "d", "e", "f", "g"]))).is_false()


func test_a_text_needs_every_gap_in_the_pool() -> void:
	var texts := [_cloze("t", ["a", "b", "c", "z"])]
	assert_dict(ClozeBoss.choose(texts, _listing(["a", "b", "c", "d"]))).is_empty()


func test_the_text_whose_gaps_come_first_wins() -> void:
	var late := _cloze("late", ["e", "f", "g", "h"])
	var early := _cloze("early", ["a", "b", "c", "d"])
	var listing := _listing(["a", "b", "c", "d", "e", "f", "g", "h"])
	var choice := ClozeBoss.choose([late, early], listing)
	assert_str(str(choice["cloze"]["id"])).is_equal("early")
	assert_array(choice["indices"]).is_equal([0, 1, 2, 3])


func test_a_shown_text_only_comes_without_another() -> void:
	var late := _cloze("late", ["e", "f", "g", "h"])
	var early := _cloze("early", ["a", "b", "c", "d"])
	var listing := _listing(["a", "b", "c", "d", "e", "f", "g", "h"])
	assert_str(str(ClozeBoss.choose([late, early], listing, {"early": 100})["cloze"]["id"])) \
			.is_equal("late")
	assert_str(str(ClozeBoss.choose([early], listing, {"early": 100})["cloze"]["id"])) \
			.is_equal("early")


func test_the_text_shown_longest_ago_comes_first() -> void:
	var a := _cloze("a", ["a", "b", "c", "d"])
	var b := _cloze("b", ["e", "f", "g", "h"])
	var c := _cloze("c", ["a", "c", "e", "g"])
	var listing := _listing(["a", "b", "c", "d", "e", "f", "g", "h"])
	var shown := {"a": 300, "b": 100, "c": 200}
	assert_str(str(ClozeBoss.choose([a, b, c], listing, shown)["cloze"]["id"])).is_equal("b")
	shown["b"] = 400
	assert_str(str(ClozeBoss.choose([a, b, c], listing, shown)["cloze"]["id"])).is_equal("c")


func test_a_form_gap_finds_the_form_task() -> void:
	var cloze := _cloze("forms", ["a", "b", "c", "d"])
	cloze["gaps"][0] = _gap("v", "went", "past_simple")
	var listing := _listing(["a", "b", "c", "d"])
	listing.append(_candidate("v"))
	assert_dict(ClozeBoss.choose([cloze], listing)).is_empty()
	listing.append(_candidate("v", "past_simple"))
	assert_array(ClozeBoss.choose([cloze], listing)["indices"]).is_equal([5, 1, 2, 3])


func test_judge_counts_each_gap() -> void:
	var gaps := [_gap("x", "café"), _gap("y", "went"), _gap("z", "seen")]
	var rows := ClozeBoss.judge(AnswerEvaluator.new(), gaps, ["cafe", "goed", ""])
	assert_bool(rows[0]["hit"]).is_true()
	assert_bool(rows[0]["exact"]).is_false()
	assert_bool(rows[1]["hit"]).is_false()
	assert_bool(rows[2]["hit"]).is_false()
	assert_str(str(rows[1]["answer"])).is_equal("went")


func test_nothing_typed_is_all_wrong() -> void:
	var rows := ClozeBoss.judge(AnswerEvaluator.new(), [_gap("x", "a"), _gap("y", "b")], [])
	assert_int(rows.filter(func(r: Dictionary) -> bool: return r["hit"]).size()).is_equal(0)


func test_wanted_names_the_tenses_and_the_words() -> void:
	var cloze := _cloze("w", ["a", "b"])
	cloze["gaps"][0] = _gap("v", "went", "past_simple")
	cloze["grammar_tags"] = ["simple_past", "present_perfect", "past_perfect"]
	assert_str(ClozeBoss.wanted(cloze)) \
			.is_equal("Verben im Simple Past, Present Perfect oder Past Perfect und Wörter auf Englisch")
	cloze["grammar_tags"] = ["past_simple"]
	cloze["gaps"] = [_gap("v", "went", "past_simple")]
	assert_str(ClozeBoss.wanted(cloze)).is_equal("Verben im Simple Past")
	cloze["gaps"] = [_gap("x", "a")]
	assert_str(ClozeBoss.wanted(cloze)).is_equal("Wörter auf Englisch")


func test_wanted_names_french_tenses_from_the_forms() -> void:
	var cloze := _cloze("w", ["a"])
	cloze["gaps"] = [_gap("lex.fr.x.prevenir", "j'ai prévenu", "fr_passe_compose"),
			_gap("lex.fr.x.suivre", "suit", "fr_pres_3sg"), _gap("lex.fr.x.tente", "tente")]
	assert_str(ClozeBoss.wanted(cloze)) \
			.is_equal("Verben im Passé composé oder Présent und Wörter auf Französisch")


func test_a_tense_gap_names_its_tense_and_counts_as_the_word() -> void:
	var gap := _gap("lex.fr.x.cacher", "caché")
	gap["tense"] = "fr_passe_compose"
	var cloze := _cloze("w", ["lex.fr.x.a", "lex.fr.x.b", "lex.fr.x.c"])
	cloze["gaps"].append(gap)
	assert_str(ClozeBoss.wanted(cloze)) \
			.is_equal("Verben im Passé composé und Wörter auf Französisch")
	assert_str(ClozeBoss.gap_key(gap)).is_equal("lex.fr.x.cacher|translate")
