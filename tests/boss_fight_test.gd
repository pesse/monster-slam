extends GdUnitTestSuite
## Der Bosskampf (scenes/battle/boss_fight.tscn, ADR 0005) — mit erfundenem Boss, erfundenen
## Sätzen und einem erfundenen Stufe-1-Backend. Kein Test startet llama-server.

const SCENE := "res://scenes/battle/boss_fight.tscn"

const BOSS := {"id": "boss.zz_test", "name": "Test-Golem", "hp": 2}

const REEF := {
	"id": "sen.zz.reef",
	"source_text": "Gestern haben wir das Riff gesehen.",
	"reference_translation": "Yesterday we saw the reef.",
	"accepted": ["We saw the reef yesterday."],
	"grammar_tags": ["past_simple"],
}
const SCHOOL := {
	"id": "sen.zz.school",
	"source_text": "Sie geht immer zu Fuß zur Schule.",
	"reference_translation": "She always walks to school.",
	"grammar_tags": ["adverb_position"],
}
const BIKE := {
	"id": "sen.zz.bike",
	"source_text": "Wann hast du das Fahrrad gekauft?",
	"reference_translation": "When did you buy the bike?",
	"grammar_tags": ["question"],
}

var _fight: Control
var _verdict_to: Callable = Callable()
var _explain_to: Callable = Callable()
var _asked := 0


func _backend(_sentence: Dictionary, _answer: String, on_done: Callable) -> void:
	_asked += 1
	_verdict_to = on_done


func _explainer(_sentence: Dictionary, _answer: String, on_done: Callable) -> void:
	_explain_to = on_done


## Ein Kampf mit oder ohne erfundenes Modell. Ohne heißt: nur die Prüfkarte.
func _build(with_model: bool, sentences: Array = [REEF, SCHOOL, BIKE]) -> void:
	_asked = 0
	_verdict_to = Callable()
	_explain_to = Callable()
	_fight = auto_free(load(SCENE).instantiate())
	_fight.start_service = false
	if with_model:
		_fight.fake_backend = _backend
		_fight.fake_explainer = _explainer
	add_child(_fight)
	_fight.begin(BOSS, sentences)


func _answer(text: String) -> void:
	(_fight.get_node("%AnswerEdit") as LineEdit).text = text
	(_fight.get_node("%SubmitButton") as Button).pressed.emit()


func _next() -> void:
	(_fight.get_node("%NextButton") as Button).pressed.emit()


func _text(node: String) -> String:
	return (_fight.get_node("%" + node) as Label).text


func test_the_first_sentence_is_on_the_table() -> void:
	_build(false)
	assert_str(_text("SourceText")).is_equal(REEF["source_text"])
	assert_str(_text("HpLabel")).contains("2/2")
	assert_str(_text("RoundLabel")).contains("1 von 3")
	assert_bool((_fight.get_node("%NextButton") as Button).disabled).is_true()


## Ein Treffer der Prüfkarte kostet den Golem 1 HP — sofort, ohne Modell. Die Musterlösung
## steht auch nach einem Treffer da: eine andere richtige Fassung zu sehen, lehrt auch.
func test_a_known_solution_hits() -> void:
	_build(true)
	_answer("We saw the reef yesterday.")
	assert_int(_asked).is_equal(0)
	assert_int(_fight.hp).is_equal(1)
	assert_str(_text("HpLabel")).contains("1/2")
	assert_str(_text("ReferenceLabel")).contains("Yesterday we saw the reef.")
	assert_bool((_fight.get_node("%NextButton") as Button).disabled).is_false()


## Nichts getippt ist kein Versuch: der Satz bleibt, der Golem auch — und die Musterlösung
## bleibt verdeckt, sonst holte man sie sich mit Enter.
func test_an_empty_answer_is_not_a_try() -> void:
	_build(true)
	_answer("   ")
	assert_str(_text("ReferenceLabel")).is_empty()
	assert_int(_fight.hp).is_equal(2)
	assert_bool((_fight.get_node("%NextButton") as Button).disabled).is_true()
	assert_int(_asked).is_equal(0)


## Ohne Modell und ohne Schlüsseltreffer gibt es kein Urteil — und ohne Urteil keinen
## Treffer. Die Musterlösung steht da, damit das Kind weiß, was gemeint war.
func test_without_a_model_an_unknown_answer_does_not_hit() -> void:
	_build(false)
	_answer("The reef was seen by us yesterday.")
	assert_int(_fight.hp).is_equal(2)
	assert_str(_text("ReferenceLabel")).contains("Yesterday we saw the reef.")
	assert_bool((_fight.get_node("%NextButton") as Button).disabled).is_false()


## Solange das Modell rechnet, nimmt der Golem keine zweite Antwort an.
func test_the_input_is_locked_while_the_model_thinks() -> void:
	_build(true)
	_answer("Yesterday, we have been at the reef.")
	assert_int(_asked).is_equal(1)
	assert_bool((_fight.get_node("%SubmitButton") as Button).disabled).is_true()
	assert_bool((_fight.get_node("%AnswerEdit") as LineEdit).editable).is_false()
	_answer("noch einmal")
	assert_int(_asked).is_equal(1)


## Das Modell hebt: ein Treffer, den der Schlüssel nicht kannte.
func test_the_model_may_lift_to_a_hit() -> void:
	_build(true)
	_answer("It was yesterday that we saw the reef.")
	_verdict_to.call({"quality": 1.0, "verdict": "correct", "feedback": "Andere Wörter, gleiche Aussage."})
	assert_int(_fight.hp).is_equal(1)


## „Falsch" steht sofort da, und „Weiter" ist schon frei. Rückmeldung und Musterlösung
## kommen erst mit der Erklärung — bis dahin steht keine Rückmeldung der Karte da.
func test_a_denial_is_shown_at_once_and_explained_later() -> void:
	_build(true)
	_answer("Yesterday we seen the reef.")
	_verdict_to.call({"quality": 0.0, "verdict": "incorrect", "feedback": "egal"})
	assert_int(_fight.hp).is_equal(2)
	assert_bool((_fight.get_node("%NextButton") as Button).disabled).is_false()
	assert_str(_text("GolemLine")).is_equal(_fight.EXPLAINING_TEXT)
	# Die Begründung des Urteils wird nie gezeigt — sie ist mit dem Schlüssel geschrieben.
	assert_str(_text("VerdictLabel")).is_empty()
	assert_str(_text("ReferenceLabel")).is_empty()
	await get_tree().process_frame
	_explain_to.call({"mistake": true, "explanation": "„seen“ steht nie allein: „saw“."})
	assert_str(_text("VerdictLabel")).is_equal("Das stimmt noch nicht:")
	assert_str(_text("ExplanationLabel")).is_equal("„seen“ steht nie allein: „saw“.")
	assert_str(_text("ReferenceLabel")).contains("Yesterday we saw the reef.")


## Findet der Erklärer keinen Fehler, steht keine Erklärung da — nur die Musterlösung.
func test_no_mistake_found_shows_only_the_reference() -> void:
	_build(true)
	_answer("The reef was what we saw yesterday.")
	_verdict_to.call({"quality": 0.0, "verdict": "incorrect"})
	await get_tree().process_frame
	_explain_to.call({"mistake": false, "explanation": ""})
	assert_str(_text("ExplanationLabel")).is_empty()
	assert_str(_text("VerdictLabel")).is_empty()
	assert_str(_text("ReferenceLabel")).contains("Yesterday we saw the reef.")


## Zwei Treffer bei 2 HP: der Golem fällt, bevor die Sätze aus sind.
func test_the_golem_can_be_beaten() -> void:
	_build(false)
	_answer("Yesterday we saw the reef.")
	_next()
	_answer("She always walks to school.")
	assert_str((_fight.get_node("%NextButton") as Button).text).is_equal("Ergebnis")
	_next()
	assert_bool(_fight.over()).is_true()
	assert_bool(_fight.won()).is_true()
	assert_str(_text("GolemLine")).is_equal(_fight.WON_TEXT)


## Sind die Sätze aus und der Golem steht noch, zieht er ab — mehr passiert nicht.
func test_the_golem_leaves_when_the_sentences_run_out() -> void:
	_build(false, [REEF, SCHOOL])
	_answer("Yesterday we saw the reef.")
	_next()
	_answer("She walks to school.")
	_next()
	assert_bool(_fight.over()).is_true()
	assert_bool(_fight.won()).is_false()
	assert_str(_text("GolemLine")).is_equal(_fight.LOST_TEXT)
	assert_str((_fight.get_node("%NextButton") as Button).text).is_equal("Noch einmal")


## Ohne passenden Satz beginnt kein Kampf, und die Szene sagt, warum.
func test_an_empty_pool_says_so() -> void:
	_build(false, [])
	assert_bool(_fight.over()).is_true()
	assert_str(_text("GolemLine")).is_equal(_fight.EMPTY_POOL_TEXT)
	assert_bool((_fight.get_node("%SubmitButton") as Button).disabled).is_true()


## Die Szene passt in das kleinste Fenster (1152×648), in jedem Zustand. Je Achse geprüft —
## is_less_equal auf Vector2 vergleicht lexikografisch.
func test_it_fits_the_smallest_window_in_every_state() -> void:
	_build(true)
	var margin := _fight.get_node("Margin") as Control
	_assert_fits(margin)
	_answer("Yesterday we seen the reef.")
	_verdict_to.call({"quality": 0.0, "verdict": "incorrect"})
	await get_tree().process_frame
	_explain_to.call({"mistake": true, "explanation": "Eine lange Erklärung. ".repeat(30)})
	await get_tree().process_frame
	_assert_fits(margin)


func _assert_fits(margin: Control) -> void:
	var need := margin.get_combined_minimum_size()
	assert_float(need.x).is_less_equal(1152.0)
	assert_float(need.y).is_less_equal(648.0)


# --- Pause, Einstellungen, Verlassen (FightFrame, ADR 0040 Punkt 10) --------------------

func after_test() -> void:
	SettingsOverlay.close()
	get_tree().paused = false


## Nach Vorwärmen und Einzoomen; Verlassen bleibt in der Szene.
func _settle() -> FightFrame:
	var frame := _fight.get_node("%Frame") as FightFrame
	frame.on_leave = func() -> void: pass
	var until := Time.get_ticks_msec() + 5000
	while (frame.is_warming() or frame.scene_zoom.is_running()) and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	return frame


func test_ctrl_p_and_the_button_pause_the_golem() -> void:
	_build(false)
	var frame := await _settle()
	frame.pause_overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_true()
	assert_bool(frame.pause_overlay.is_shown()).is_true()
	frame.pause_overlay.toggle_requested.emit(true)
	assert_bool(get_tree().paused).is_false()
	(_fight.get_node("%PauseButton") as Button).pressed.emit()
	assert_bool(frame.is_paused()).is_true()


## In der Antwortzeile ist ein bares P ein Buchstabe, Strg+P pausiert.
func test_bare_p_types_in_the_answer() -> void:
	_build(false)
	var frame := await _settle()
	(_fight.get_node("%AnswerEdit") as LineEdit).grab_focus()
	assert_bool(_fight.is_typing()).is_true()
	frame.pause_overlay.toggle_requested.emit(true)
	assert_bool(get_tree().paused).is_false()
	frame.pause_overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_true()


## Während das Modell urteilt: keine Pause, keine Einstellungen.
func test_the_verdict_locks_pause_and_settings() -> void:
	_build(true)
	var frame := await _settle()
	_answer("Yesterday, we have been at the reef.")
	assert_bool(_fight.is_busy()).is_true()
	frame.pause_overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_false()
	assert_bool(SettingsOverlay.open()).is_false()
	_verdict_to.call({"quality": 1.0, "verdict": "correct"})
	assert_bool(SettingsOverlay.open()).is_true()


## F10 öffnet die Einstellungen über dem Kampf, der Baum steht so lange.
func test_f10_opens_the_settings_over_the_golem() -> void:
	_build(false)
	await _settle()
	assert_bool(SettingsOverlay.open()).is_true()
	assert_bool(get_tree().paused).is_true()
	SettingsOverlay.close()
	assert_bool(get_tree().paused).is_false()


## Vor dem ersten Urteil geht Esc sofort, danach fragt es; die Rückfrage hält den Baum an.
func test_escape_asks_once_a_sentence_is_judged() -> void:
	_build(false)
	var frame := await _settle()
	_answer("Yesterday we saw the reef.")
	frame.leave_requested.emit()
	assert_bool(frame.is_asking()).is_true()
	assert_bool(get_tree().paused).is_true()
	(frame.confirm.get_node("%CancelButton") as Button).pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_bool(frame.is_leaving()).is_false()
	frame.leave_requested.emit()
	(frame.confirm.get_node("%ActionButton") as Button).pressed.emit()
	assert_bool(frame.is_leaving()).is_true()


func test_escape_before_any_answer_leaves_at_once() -> void:
	_build(false)
	var frame := await _settle()
	frame.leave_requested.emit()
	assert_bool(frame.is_asking()).is_false()
	assert_bool(frame.is_leaving()).is_true()


## Ist der Kampf vorbei, gibt es keine Pause mehr.
func test_no_pause_after_the_fight() -> void:
	_build(false, [])
	var frame := await _settle()
	frame.pause_overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_false()
