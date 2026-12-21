extends GdUnitTestSuite
## Der Lückentext im Wehrgang (ADR 0041, Nachtrag): Lücken mit Fachbegriff, jede fünfte Welle
## der Golem, jede Lücke wie ein erster Versuch. Mit erfundenen Begriffen und einem
## erfundenen Text, ohne Buchung in Lernstand, Erfahrung und Wallet.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
const SCENE := "res://scenes/battle/rampart_form.tscn"
const TEXT_ID := "cloze.zz.rampart"
## Die Lücken des Texts: die ersten vier erfundenen Begriffe.
const GAP_TERMS := ["a", "b", "c", "d"]

var _fight: Fight
var _form: RampartForm
var _learned: PackedStringArray


func before_test() -> void:
	_learned = SkillBook.unlocked
	SkillBook.unlocked = PackedStringArray()


func after_test() -> void:
	ContentRegistry.cloze.erase(TEXT_ID)
	SkillBook.unlocked = _learned
	GameState.reset()
	RunRequest.start_expert()


func _terms(count := 6) -> Array:
	var out: Array = []
	for id in "abcdefghijklmnopqrstuvwxyz".left(count):
		out.append({"id": "term.zz.%s" % id, "term": "Begriff %s" % id,
				"definition": "Beschreibung %s" % id, "topic": "topic.zz.t"})
	return out


func _text(letters: Array = GAP_TERMS) -> Dictionary:
	var text := ""
	var gaps: Array = []
	for i in letters.size():
		text += "Dann {%d} und " % i
		gaps.append({"term_id": "term.zz.%s" % letters[i], "answer": "Begriff %s" % letters[i],
				"accepted": ["Begriff %s" % letters[i]]})
	return {"id": TEXT_ID, "book": "zz", "unit": 1, "text": text + "fertig.", "gaps": gaps}


## Gerüst und Form mit `terms`, der Text liegt in der Registry.
func _make(text: Dictionary, terms: Array = _terms()) -> void:
	ContentRegistry.cloze[TEXT_ID] = text
	_form = load(SCENE).instantiate()
	_form.book_results = false
	_fight = auto_free(load(FIGHT_SCENE).instantiate())
	_fight.form = _form
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_form.use_terms(terms, 0)
	_fight.begin()


## Welle 5 mit dem Golem; sein Auftritt wird übersprungen, die Tafel ist offen.
func _open_cloze_wave() -> void:
	_make(_text())
	_fight._start_wave(MiniBoss.EVERY)
	_form._wave_gen += 1
	_form._open_cloze()


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	return event


# --- ClozeBoss --------------------------------------------------------------------

func test_a_term_gap_finds_the_question_from_the_description() -> void:
	var pool := TermQuiz.questions(_terms())
	var choice := ClozeBoss.choose([_text()], pool)
	assert_dict(choice["cloze"]).is_equal(_text())
	for i: int in choice["indices"]:
		assert_str(str(pool[i]["direction"])).is_equal(TermQuiz.DEF_TO_TERM)
	var asked: Array = (choice["indices"] as Array).map(func(i: int) -> String:
		return str(pool[i]["term"]["id"]))
	assert_array(asked).contains_exactly(
			GAP_TERMS.map(func(letter: String) -> String: return "term.zz." + letter))


func test_a_term_text_needs_every_term_in_the_pool() -> void:
	var pool := TermQuiz.questions(_terms(3))
	assert_dict(ClozeBoss.choose([_text()], pool)).is_empty()


func test_a_term_text_asks_for_terms() -> void:
	assert_bool(ClozeBoss.has_terms(_text())).is_true()
	assert_str(ClozeBoss.wanted(_text())).is_equal(ClozeBoss.TERMS_WANTED)


# --- Wehrgang ---------------------------------------------------------------------

func test_the_fifth_wave_belongs_to_the_golem() -> void:
	_make(_text())
	_fight._start_wave(MiniBoss.EVERY)
	assert_str(str(_form.cloze().get("id", ""))).is_equal(TEXT_ID)
	assert_int(_form.standing()).is_equal(0)
	assert_int(GameState.wave_total).is_equal(GAP_TERMS.size())
	assert_int(int(_form.open_wave()["remaining"])).is_equal(GAP_TERMS.size())


func test_other_waves_have_no_golem() -> void:
	_make(_text())
	_fight._start_wave(MiniBoss.EVERY - 1)
	assert_dict(_form.cloze()).is_empty()
	assert_int(_form.standing()).is_greater(0)


func test_without_a_fitting_text_the_fifth_wave_is_ordinary() -> void:
	_make(_text(["a", "b", "c", "z"]))
	_fight._start_wave(MiniBoss.EVERY)
	assert_dict(_form.cloze()).is_empty()
	assert_int(_form.standing()).is_greater(0)


func test_the_golem_runs_up_and_opens_the_panel() -> void:
	_make(_text())
	_fight._start_wave(MiniBoss.EVERY)
	var panel: ClozePanel = _form._cloze_panel
	assert_bool(panel.is_open()).is_false()
	var until := Time.get_ticks_msec() + 15000
	while not panel.is_open() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	assert_bool(panel.is_open()).is_true()
	assert_bool(_form._stage.has_golem()).is_true()


func test_every_gap_books_like_a_first_try() -> void:
	_open_cloze_wave()
	var health := GameState.fortress_health
	_form._on_cloze_submitted(["Begriff a", "begriff b", "", "falsch"])
	await _form._on_cloze_closed()
	assert_array(_form.booked).is_equal([
		{"learnable_id": TermQuiz.learnable_id(TermQuiz.DEF_TO_TERM, "term.zz.a"), "correct": true},
		{"learnable_id": TermQuiz.learnable_id(TermQuiz.DEF_TO_TERM, "term.zz.b"), "correct": true},
		{"learnable_id": TermQuiz.learnable_id(TermQuiz.DEF_TO_TERM, "term.zz.c"), "correct": false},
		{"learnable_id": TermQuiz.learnable_id(TermQuiz.DEF_TO_TERM, "term.zz.d"), "correct": false},
	])
	assert_int(GameState.fortress_health).is_equal(health - 2 * RampartForm.miss_damage(MiniBoss.EVERY))
	assert_bool(_form._stage.has_golem()).is_false()


func test_the_reveal_shows_each_gap_as_description_to_term() -> void:
	_open_cloze_wave()
	_form._on_cloze_submitted(["Begriff a", "", "", ""])
	await _form._on_cloze_closed()
	var played: Array = _form.open_wave()["played"]
	assert_int(played.size()).is_equal(GAP_TERMS.size())
	assert_str(str(played[0]["prompt"])).is_equal("Beschreibung a")
	assert_array(played[0]["answers"]).is_equal(["Begriff a"])
	assert_bool(bool(played[0]["leaked"])).is_false()
	assert_bool(bool(played[1]["leaked"])).is_true()


func test_a_booked_text_ends_the_wave() -> void:
	_open_cloze_wave()
	var ended: Array = []
	_form.wave_finished.connect(func(result: Dictionary) -> void: ended.append(result))
	_form._on_cloze_submitted(["Begriff a", "Begriff b", "Begriff c", "Begriff d"])
	await _form._on_cloze_closed()
	assert_int(ended.size()).is_equal(1)
	assert_int(int(ended[0]["correct"])).is_equal(GAP_TERMS.size())
	assert_int(int(ended[0]["missed"])).is_equal(0)


func test_wrong_gaps_can_fell_the_wall() -> void:
	_open_cloze_wave()
	GameState.fortress_health = 1
	_form._on_cloze_submitted(["", "", "", ""])
	await _form._on_cloze_closed()
	assert_bool(_form.over()).is_true()


func test_the_panel_owns_the_keys() -> void:
	_open_cloze_wave()
	assert_bool(_form.is_typing()).is_true()
	var handled := get_viewport().is_input_handled()
	var selected := _form._selected
	_form._input(_key(KEY_TAB))
	assert_bool(get_viewport().is_input_handled()).is_equal(handled)
	assert_int(_form._selected).is_equal(selected)


func test_a_locked_fight_locks_the_panel() -> void:
	_open_cloze_wave()
	_form.set_input_enabled(false)
	assert_bool(_form._cloze_panel.get("_locked")).is_true()
	_form.set_input_enabled(true)
	assert_bool(_form._cloze_panel.get("_locked")).is_false()


## Rasten auf der Tafel bucht nichts; fortgesetzt kommt der Golem mit demselben Text wieder.
func test_a_rested_text_brings_the_golem_back() -> void:
	_open_cloze_wave()
	var open := _form.open_wave()
	_form.stop_wave()
	assert_bool(_form._cloze_panel.is_open()).is_false()
	assert_array(_form.booked).is_empty()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_fight._saved_wave(open)))
	_fight._start_wave(MiniBoss.EVERY, Fight._carry_of(saved))
	assert_str(str(_form.cloze().get("id", ""))).is_equal(TEXT_ID)
	assert_int(_form.standing()).is_equal(0)
	assert_int(GameState.wave_total).is_equal(GAP_TERMS.size())


## Passt kein Text mehr, kommen die offenen Lücken als gewöhnliche Monster.
func test_a_rested_text_that_no_longer_fits_comes_back_as_monsters() -> void:
	_open_cloze_wave()
	var open := _form.open_wave()
	_form.stop_wave()
	ContentRegistry.cloze.erase(TEXT_ID)
	_fight._start_wave(MiniBoss.EVERY, open)
	assert_dict(_form.cloze()).is_empty()
	assert_int(_form.standing()).is_equal(GAP_TERMS.size())


## Ist der Text gebucht, bringt der Rest der Welle keinen Golem.
func test_a_booked_text_is_not_carried() -> void:
	_open_cloze_wave()
	_form._on_cloze_submitted(["Begriff a", "", "", ""])
	_form._on_cloze_closed()
	assert_bool(_form.open_wave().has("mini_boss")).is_false()
