extends GdUnitTestSuite
## Der Duell-Mini-Boss (ADR 0042): welche Aufgaben, welche Karten, wie viel Zeit.
##
## Mit erfundenen Kandidaten in der Form einer WaveGenerator.listing(), ohne Sprachdaten.


func _translate(source: String, direction := "de_to_en", help := false) -> Dictionary:
	return {"source": {"id": source}, "learnable_id": "translate:%s:%s" % [direction, source],
		"definition": {"task_type": "translate", "direction": direction}, "help": help}


func _form(source: String, form: String) -> Dictionary:
	return {"source": {"id": source}, "learnable_id": "conj:%s:%s" % [form, source],
		"definition": {"task_type": "conjugation", "requires_form": form}}


func test_forms_defend_and_translations_from_german_attack() -> void:
	var listing := [_form("go", "past"), _translate("house"), _translate("tree", "en_to_de"),
		_form("see", "past"), _translate("castle")]
	var tasks := DuelBoss.tasks(listing)
	assert_array(tasks["pick"]).is_equal([0, 3])
	assert_array(tasks["type"]).is_equal([1, 4])


## Ohne genug Formen wählt die Abwehr unter den Übersetzungen.
func test_without_forms_the_defence_picks_translations() -> void:
	var listing := [_form("go", "past"), _translate("house"), _translate("castle")]
	assert_array(DuelBoss.tasks(listing)["pick"]).is_equal([1, 2])


func test_too_few_translations_from_german_bring_no_duel() -> void:
	var listing := [_form("go", "past"), _form("see", "past"), _translate("house"),
		_translate("castle", "en_to_de")]
	assert_dict(DuelBoss.tasks(listing)).is_empty()


## Noch nicht eingeführte Aufgaben (`help`) füllen nur auf, und zwar hinten.
func test_tasks_not_yet_introduced_only_fill_up() -> void:
	var listing := [_translate("tree", "de_to_en", true), _form("go", "past"),
		_form("see", "past"), _translate("house"), _translate("castle")]
	assert_array(DuelBoss.tasks(listing)["type"]).is_equal([3, 4])
	listing[4] = _translate("castle", "en_to_de")
	assert_array(DuelBoss.tasks(listing)["type"]).is_equal([3, 0])


func test_the_least_asked_task_comes_next_but_never_twice_in_a_row() -> void:
	assert_int(DuelBoss.next_task([3, 5, 7], {3: 1, 5: 0, 7: 0}, -1)).is_equal(5)
	assert_int(DuelBoss.next_task([3, 5, 7], {3: 1, 5: 1, 7: 1}, 3)).is_equal(5)
	assert_int(DuelBoss.next_task([3], {3: 4}, 3)).is_equal(3)
	assert_int(DuelBoss.next_task([], {}, -1)).is_equal(-1)


func test_cards_hold_the_answer_once_and_near_forms_first() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cards := DuelBoss.options("went", ["went"], ["gone", "going", "went", "go"],
			["saw", "wrote"], AnswerEvaluator.new(), rng)
	var options: Array = cards["options"]
	assert_int(options.size()).is_equal(DuelBoss.CARDS)
	assert_str(str(options[int(cards["answer"])])).is_equal("went")
	assert_int(options.count("went")).is_equal(1)
	for value in options:
		assert_bool(value in ["went", "gone", "going", "go"]).is_true()


## Eine Karte, die als Antwort gälte (hier eine Alternative), ist keine falsche.
func test_an_accepted_spelling_is_no_wrong_card() -> void:
	var cards := DuelBoss.options("learned", ["learned", "learnt"], ["learnt"], ["saw"],
			AnswerEvaluator.new(), RandomNumberGenerator.new())
	assert_array(cards["options"]).contains_exactly_in_any_order(["learned", "saw"])


func test_without_any_wrong_card_there_is_no_question() -> void:
	assert_dict(DuelBoss.options("went", ["went"], ["went", ""], [], AnswerEvaluator.new(),
			RandomNumberGenerator.new())).is_empty()


## Langsamer heißt mehr Zeit, wie beim Monster.
func test_a_slower_task_gets_more_time() -> void:
	assert_float(DuelBoss.window(6.0, WaveGenerator.REFERENCE_SPEED)).is_equal_approx(6.0, 0.001)
	assert_float(DuelBoss.window(6.0, WaveGenerator.REFERENCE_SPEED * 0.7)).is_greater(6.0)
