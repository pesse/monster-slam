extends GdUnitTestSuite
## Der Schreib-Boss (scenes/battle/writing_boss.tscn, ADR 0023) — mit erfundener Aufgabe
## (tests/fixtures/writing/summary_fixture.json), einem erfundenen Backend und einer
## Stub-Bühne. Kein Test spricht mit dem Dienst.

const SCENE := "res://scenes/battle/writing_boss.tscn"
const SETUP_SCENE := "res://scenes/ui/session_setup.tscn"
const FIXTURE := "res://tests/fixtures/writing/summary_fixture.json"
const PROFILE := "zz-writing-boss-test"
const KEY_FILE := "user://zz-writing-boss-keys.cfg"

const BOSS := {"id": "boss.zz_rambler", "name": "Test-Rambler", "writing_rule": {"kind": "summary"}}

## Eine Summary, die alles erfüllt: Titel und Autor im ersten Satz, im Zielbereich, keine
## direkte Rede, keine Meinung, nichts abgeschrieben.
const GOOD := "In the short story The Lighthouse Cat by Mara Linden, an old keeper called Tom looks after the lamp of a lighthouse on an island together with his cat Pepper. One stormy night the lamp stops working, and a small fishing boat is in danger of hitting the rocks. Tom is too slow for the wet stairs, so Pepper fetches a rope that is tied to an old lantern. Together they pull it up, and Tom holds the burning lantern in the window. The boat turns away and reaches the harbour safely. The next day the fishermen thank Tom, but he says that the cat deserves the thanks."

## Beleg für die Einleitung — wörtlich aus GOOD.
const INTRO := "The Lighthouse Cat by Mara Linden"

## Belege für die Kernpunkte — wörtlich aus GOOD.
const QUOTES := {
	"kp1": "an old keeper called Tom looks after the lamp",
	"kp2": "a small fishing boat is in danger of hitting the rocks",
	"kp3": "Pepper fetches a rope that is tied to an old lantern",
	"kp4": "The boat turns away and reaches the harbour safely",
	"kp5": "the fishermen thank Tom",
}


## Eine Bühne, die nur mitschreibt, was der Kampf von ihr will.
class StubStage:
	extends Node3D
	var stack_count := 0
	var calls: Array = []
	var mouth := Vector2.INF
	var peeking := false

	func mouth_on_screen() -> Vector2:
		return mouth

	func is_peeking() -> bool:
		return peeking

	func mutter(seconds: float) -> void:
		calls.append(["mutter", seconds])

	func set_focus(front: bool) -> void:
		calls.append(["set_focus", front])

	func speak() -> void:
		calls.append(["speak"])

	func drop_stack(index: int) -> void:
		calls.append(["drop_stack", index])

	func hold_stack(index: int) -> void:
		calls.append(["hold_stack", index])

	func restore_all() -> void:
		calls.append(["restore_all"])

	func gloat() -> void:
		calls.append(["gloat"])

	func fall() -> void:
		calls.append(["fall"])

	func named(method: String) -> Array:
		return calls.filter(func(c): return c[0] == method)


var _fight: WritingBoss
var _stage: StubStage
var _task: Dictionary
var _reply_to: Callable = Callable()
var _asked := 0
var _asked_text := ""
var _submitted: Array = []


func before_test() -> void:
	_task = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	_submitted = []
	_reply_to = Callable()
	_asked = 0


func after_test() -> void:
	SettingsOverlay.close()
	get_tree().paused = false
	DirAccess.remove_absolute(WritingLog.path(PROFILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(KEY_FILE))
	ApiKeys.path = ApiKeys.DEFAULT_PATH
	ContentRegistry.writing.erase(str(_task.get("id", "")))
	if EventBus.writing_submitted.is_connected(_on_submitted):
		EventBus.writing_submitted.disconnect(_on_submitted)


func _backend(_t: Dictionary, text: String, on_done: Callable) -> void:
	_asked += 1
	_asked_text = text
	_reply_to = on_done


func _on_submitted(entry: Dictionary) -> void:
	_submitted.append(entry)


func _build() -> void:
	_stage = StubStage.new()
	_fight = auto_free(load(SCENE).instantiate())
	_fight.stage = _stage
	_fight.fake_backend = _backend
	_fight.reveal_step = 0.0
	_fight.log_profile = PROFILE
	add_child(_fight)
	_fight.begin(BOSS, _task)


func _press(panel: String, button: String) -> void:
	(_fight.get_node("%" + panel).get_node("%" + button) as Button).pressed.emit()


func _type(panel: String, text: String) -> void:
	var edit: TextEdit = _fight.get_node("%" + panel).get_node("%TextEdit")
	edit.text = text
	edit.text_changed.emit()


func _editor_text(panel: String) -> String:
	return (_fight.get_node("%" + panel).get_node("%TextEdit") as TextEdit).text


## Zur ersten Abgabe: Begegnung → Lesen → Schreiben, Text tippen, abgeben.
func _write_and_submit(text: String) -> void:
	_press("Encounter", "ActionButton")
	_press("Reading", "WriteButton")
	_type("Writing", text)
	_press("Writing", "SubmitButton")


## Eine Modellantwort: Einleitung erfüllt, alle Kernpunkte erfasst außer `missing`, Präsens,
## keine Rede, keine Meinung, Fehler wie gegeben.
func _result(missing: Array = [], errors: Array = []) -> Dictionary:
	var points: Array = []
	for id in QUOTES:
		points.append({"id": id, "covered": not missing.has(id), "quote": QUOTES[id] if not missing.has(id) else ""})
	return {"intro": {"met": true, "quote": INTRO}, "key_points": points, "present_tense": true,
			"tense_quotes": [], "direct_speech": [], "copied": [], "opinion": [], "errors": errors}


func _reply(result: Dictionary, note := "", billed := true) -> void:
	_reply_to.call({
		"result": result,
		"usage": {"model": "claude-opus-5-5", "input_tokens": 1200 if billed else 0,
				"output_tokens": 300 if billed else 0,
				"cache_read_input_tokens": 0, "cache_creation_input_tokens": 0, "seconds": 4.2},
		"note": note,
	})


func _row_icons(panel: String, list: String) -> Array:
	var out: Array = []
	for row in _fight.get_node("%" + panel).get_node("%" + list).get_children():
		if (row as Control).visible:
			out.append((row as WritingCriterionRow).icon())
	return out


## Die Testsummary selbst passt — sonst prüfte jeder Test unten etwas anderes.
func test_the_good_summary_fits_the_task() -> void:
	assert_bool(SummaryCard.check(_task, GOOD)["length_ok"]).is_true()
	assert_bool(GOOD.contains(INTRO)).is_true()
	for id in QUOTES:
		assert_bool(GOOD.contains(QUOTES[id])).is_true()


func test_the_fight_opens_with_the_encounter() -> void:
	_build()
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.ENCOUNTER)
	assert_bool((_fight.get_node("%Encounter") as Control).visible).is_true()
	assert_str((_fight.get_node("%Encounter").get_node("%TaskTitle") as Label).text).contains("The Lighthouse Cat")
	assert_str((_fight.get_node("%StackLabel") as Label).text).contains("5/5")
	assert_array(_stage.named("set_focus")).contains([["set_focus", true]])
	assert_int(_stage.stack_count).is_equal(WritingJudge.CRITERIA.size())


## Begegnung → Lesen → Schreiben; zwischendurch zurück zur Vorlage, ohne dass der Text weg ist.
func test_the_phases_follow_each_other_and_keep_the_text() -> void:
	_build()
	_press("Encounter", "ActionButton")
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.READING)
	assert_bool((_fight.get_node("%Reading") as Control).visible).is_true()
	assert_bool((_fight.get_node("%Encounter") as Control).visible).is_false()
	assert_array(_stage.calls.back()).is_equal(["set_focus", false])
	_press("Reading", "WriteButton")
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.WRITING)
	_type("Writing", "In the story")
	_press("Writing", "ReadButton")
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.READING)
	_press("Reading", "WriteButton")
	assert_str(_editor_text("Writing")).is_equal("In the story")


## Die Randleiste rechnet Wortzahl und Länge mit (entprellt; hier direkt angestoßen).
func test_the_sidebar_counts_words_and_checks_the_length() -> void:
	_build()
	_press("Encounter", "ActionButton")
	_press("Reading", "WriteButton")
	_type("Writing", GOOD)
	_fight._refresh_checks()
	var words := SummaryCard.split_words(GOOD).size()
	assert_str((_fight.get_node("%Writing").get_node("%Words") as Label).text).is_equal("%d Wörter" % words)
	assert_array(_row_icons("Writing", "Checks")).is_equal(["✔"])
	_type("Writing", "I think the story is great.")
	_fight._refresh_checks()
	assert_array(_row_icons("Writing", "Checks")).is_equal(["○"])


## Leer abgeben ist keine Abgabe: kein Aufruf, die Phase bleibt.
func test_an_empty_text_is_not_submitted() -> void:
	_build()
	_write_and_submit("   ")
	assert_int(_asked).is_equal(0)
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.WRITING)


## Abgabe → Aufladen → Kriterien: was erfüllt ist, wirft seinen Stapel ab, der Rest hält.
func test_a_submission_drops_the_stacks_of_met_criteria() -> void:
	_build()
	_write_and_submit(GOOD)
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.ATTACK)
	assert_bool(_fight.pending()).is_true()
	assert_int(_asked).is_equal(1)
	assert_str(_asked_text).is_equal(GOOD)
	# Solange er urteilt, gibt es keine zweite Abgabe.
	_fight.submit()
	assert_int(_asked).is_equal(1)
	_reply(_result(["kp5"]))
	assert_bool(_fight.pending()).is_false()
	assert_int(_fight.rounds).is_equal(1)
	# content (Index 1) hält, alles andere fällt.
	assert_array(_stage.named("drop_stack")).is_equal([["drop_stack", 0], ["drop_stack", 2],
			["drop_stack", 3], ["drop_stack", 4]])
	assert_array(_stage.named("hold_stack")).is_equal([["hold_stack", 1]])
	assert_array(_row_icons("Attack", "Criteria")).is_equal(["✔", "✖", "✔", "✔", "✔"])
	assert_str((_fight.get_node("%StackLabel") as Label).text).contains("1/5")
	assert_bool(_fight.won()).is_false()


## Kein Urteil vom Dienst: der Text bleibt, der Grund steht da, die Abgabe zählt nicht.
func test_a_service_failure_keeps_the_text_and_does_not_count() -> void:
	_build()
	EventBus.writing_submitted.connect(_on_submitted)
	_write_and_submit(GOOD)
	_reply({}, "Keine Verbindung zum Dienst.", false)
	assert_int(_fight.rounds).is_equal(0)
	assert_str(_fight.last_note).is_equal("Keine Verbindung zum Dienst.")
	assert_str((_fight.get_node("%Attack").get_node("%Note") as Label).text).contains("Keine Verbindung")
	assert_array(_stage.named("drop_stack")).is_empty()
	assert_array(_submitted).is_empty()
	assert_array(WritingLog.entries(PROFILE)).is_empty()
	_press("Attack", "ContinueButton")
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.WRITING)
	assert_str(_editor_text("Writing")).is_equal(GOOD)
	assert_str(_fight.text).is_equal(GOOD)


## Ein unbrauchbares Urteil zählt im Kampf nicht, seine Kosten werden trotzdem gebucht.
func test_a_billed_failure_is_logged_as_failed() -> void:
	_build()
	EventBus.writing_submitted.connect(_on_submitted)
	_write_and_submit(GOOD)
	_reply({}, "Die Antwort hatte nicht die erwartete Form.")
	assert_int(_fight.rounds).is_equal(0)
	assert_array(_stage.named("drop_stack")).is_empty()
	var entries := WritingLog.entries(PROFILE)
	assert_int(entries.size()).is_equal(1)
	assert_bool(bool(entries[0]["failed"])).is_true()
	assert_array(entries[0]["met"]).is_empty()
	assert_int(int(entries[0]["in"])).is_equal(1200)
	assert_int(_submitted.size()).is_equal(1)


## Erste Abgabe: der Inhalt hält, ein schwerer Fehler auch, beide markiert. Überarbeiten,
## erneut abgeben — der Rest fällt, und The Rambler ist besiegt. Gefallene Stapel kommen
## nicht zurück, auch wenn die zweite Antwort sie anders sähe.
func test_revising_wins_and_fallen_stacks_stay_fallen() -> void:
	_build()
	var ended: Array = []
	var on_ended := func(id: String, won: bool) -> void: ended.append([id, won])
	EventBus.boss_ended.connect(on_ended)
	_write_and_submit(GOOD)
	var error := {"quote": "too slow for the wet stairs", "category": "word_choice",
			"severity": "major", "hint": "Use 'slippery' instead of 'wet'."}
	_reply(_result(["kp5"], [error]))
	assert_array(_row_icons("Attack", "Criteria")).is_equal(["✔", "✖", "✔", "✖", "✔"])
	_press("Attack", "ContinueButton")
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.REVISION)
	assert_str(_editor_text("Revision")).is_equal(GOOD)
	var marks: Array = _fight.get_node("%Revision").get_node("%Marks").get_children()
	assert_int(marks.size()).is_equal(1)
	assert_str((marks[0] as WritingMarkRow).quote).is_equal("too slow for the wet stairs")
	# Der Hinweis verrät die Lösung nicht (WritingJudge setzt auf die Regel zurück).
	assert_str((marks[0] as WritingMarkRow).hint()).not_contains("slippery")
	# Überarbeiten: anderer Wortlaut, erneut abgeben.
	var revised := GOOD.replace("too slow for the wet stairs", "too slow for the stairs")
	_type("Revision", revised)
	_press("Revision", "SubmitButton")
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.ATTACK)
	assert_str(_asked_text).is_equal(revised)
	# Die zweite Antwort sieht plötzlich die Zeitform falsch — die Textsorte ist aber schon
	# gefallen und bleibt es.
	var second := _result()
	second["present_tense"] = false
	second["tense_quotes"] = ["The boat turns away"]
	_reply(second)
	assert_int(_fight.rounds).is_equal(2)
	assert_bool(_fight.won()).is_true()
	assert_int(_stage.named("drop_stack").size()).is_equal(5)
	_press("Attack", "ContinueButton")
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.VICTORY)
	assert_array(_stage.named("fall")).is_not_empty()
	assert_array(ended).is_equal([[BOSS["id"], true]])
	EventBus.boss_ended.disconnect(on_ended)


## Je gewertete Abgabe ein Eintrag in WritingLog und ein Signal — mit genau den Feldern des
## Vertrags und ohne Text.
func test_each_judged_submission_is_logged() -> void:
	_build()
	EventBus.writing_submitted.connect(_on_submitted)
	_write_and_submit(GOOD)
	_reply(_result(["kp5"]))
	var entries := WritingLog.entries(PROFILE)
	assert_int(entries.size()).is_equal(1)
	var entry: Dictionary = entries[0]
	assert_str(entry["boss"]).is_equal(BOSS["id"])
	assert_str(entry["task"]).is_equal(_task["id"])
	assert_int(int(entry["round"])).is_equal(1)
	assert_str(entry["model"]).is_equal("claude-opus-5-5")
	assert_int(int(entry["in"])).is_equal(1200)
	assert_int(int(entry["out"])).is_equal(300)
	assert_float(float(entry["s"])).is_equal(4.2)
	assert_array(entry["met"]).is_equal(["intro", "genre", "language", "length"])
	assert_int(int(entry["words"])).is_equal(SummaryCard.split_words(GOOD).size())
	assert_int(_submitted.size()).is_equal(1)
	assert_array((_submitted[0] as Dictionary).keys()).contains_exactly_in_any_order(WritingLog.FIELDS)
	assert_str(JSON.stringify(_submitted[0])).not_contains("Lighthouse")


## Ohne Aufgabe im Bereich gibt es nichts zu schreiben.
func test_without_a_task_there_is_nothing_to_write() -> void:
	_build()
	_fight.begin(BOSS, {})
	assert_int(_fight.phase).is_equal(WritingBoss.Phase.EMPTY)
	_fight.submit()
	assert_int(_asked).is_equal(0)


## Die Auswahl der Aufgabe folgt dem Scope: Unit-, Teil- und Buch-Schlüssel, leer = alle.
func test_tasks_follow_the_scope() -> void:
	ContentRegistry.writing[_task["id"]] = _task
	assert_array(WritingBoss.tasks_in_scope(BOSS, ["test/1"])).contains([_task])
	assert_array(WritingBoss.tasks_in_scope(BOSS, ["test/1/2"])).contains([_task])
	assert_array(WritingBoss.tasks_in_scope(BOSS, ["test"])).contains([_task])
	assert_array(WritingBoss.tasks_in_scope(BOSS, [])).contains([_task])
	assert_array(WritingBoss.tasks_in_scope(BOSS, ["test/2"])).not_contains([_task])
	var mediation := {"id": "boss.zz_m", "writing_rule": {"kind": "mediation"}}
	assert_array(WritingBoss.tasks_in_scope(mediation, ["test/1"])).not_contains([_task])


## Ohne Schlüssel gibt es The Rambler nicht — auch wenn eine Aufgabe im Bereich liegt.
func test_no_key_no_rambler() -> void:
	ContentRegistry.writing[_task["id"]] = _task
	assert_bool(WritingBoss.can_start_with(false, ["test/1"])).is_false()
	assert_bool(WritingBoss.can_start_with(true, ["test/2"])).is_false()
	if not ContentRegistry.get_entry("bosses", WritingBoss.BOSS_ID).is_empty():
		assert_bool(WritingBoss.can_start_with(true, ["test/1"])).is_true()


## Der Knopf in „Runde vorbereiten“ ist ohne Schlüssel unsichtbar, nicht gesperrt.
func test_the_entry_button_is_invisible_without_a_key() -> void:
	ApiKeys.path = KEY_FILE
	assert_bool(ApiKeys.available()).is_false()
	var setup: Control = auto_free(load(SETUP_SCENE).instantiate())
	add_child(setup)
	assert_bool((setup.get_node("%WritingStartButton") as Button).visible).is_false()


# --- Wortschatz-Bonus ---------------------------------------------------------------------

## Erfundene Lexeme der Unit; fünf davon stehen in GOOD („looks after“ gebeugt, „boat“ im
## Lemma „fishing boat“, „fetch“ als „fetches“).
const UNIT_LEXEMES := [
	{"id": "lex.zz.keeper", "type": "noun", "lemma_en": "keeper"},
	{"id": "lex.zz.look_after", "type": "verb", "lemma_en": "look after sb./sth."},
	{"id": "lex.zz.fishing_boat", "type": "noun", "lemma_en": "fishing boat"},
	{"id": "lex.zz.fetch", "type": "verb", "lemma_en": "fetch sth."},
	{"id": "lex.zz.harbour", "type": "noun", "lemma_en": "harbour"},
	{"id": "lex.zz.volcano", "type": "noun", "lemma_en": "volcano"},
]


func _build_with_words() -> void:
	_build()
	_fight.use_unit_lexemes(UNIT_LEXEMES)


func test_without_unit_words_there_is_no_bonus_row() -> void:
	_build()
	assert_bool(_fight.has_bonus()).is_false()
	_write_and_submit(GOOD)
	_reply(_result())
	assert_int(_row_icons("Attack", "Criteria").size()).is_equal(WritingJudge.CRITERIA.size())


func test_the_sidebar_counts_unit_words_while_typing() -> void:
	_build_with_words()
	_press("Encounter", "ActionButton")
	_press("Reading", "WriteButton")
	_type("Writing", "The keeper looks after the lamp.")
	_fight._refresh_checks()
	assert_int(_fight.unit_words.size()).is_equal(2)
	_type("Writing", GOOD)
	_fight._refresh_checks()
	assert_int(_fight.unit_words.size()).is_equal(5)


func test_the_bonus_needs_the_content_first() -> void:
	_build_with_words()
	_write_and_submit(GOOD)
	_reply(_result(["kp5"]))
	assert_bool(_fight.bonus).is_false()
	assert_str(_row_icons("Attack", "Criteria").back()).is_equal("○")


func test_the_bonus_comes_with_the_content_and_stays() -> void:
	_build_with_words()
	_write_and_submit(GOOD)
	_reply(_result())
	assert_bool(_fight.bonus).is_true()
	assert_str(_row_icons("Attack", "Criteria").back()).is_equal("✨")
	assert_int(int(WritingLog.entries(PROFILE)[0]["unit_words"])).is_equal(5)


## Gemurmelt wird nur hinter einem Overlay und nur bei einem Auftritt am Bildrand.
func test_he_mutters_only_while_peeking_behind_an_overlay() -> void:
	_build()
	var mumble: Control = _fight.get_node("%Mumble")
	_stage.mouth = Vector2(100, 300)
	_stage.peeking = true
	_fight._process(5.0)
	assert_bool(mumble.visible).is_false()
	_press("Encounter", "ActionButton")
	_stage.peeking = false
	_fight._process(5.0)
	assert_bool(mumble.visible).is_false()
	_stage.peeking = true
	_fight._process(WritingBoss.MUMBLE_DELAY + 0.1)
	assert_bool(mumble.visible).is_true()
	assert_int(_stage.named("mutter").size()).is_equal(1)
	assert_str((_fight.get_node("%MumbleLine") as Label).text).is_not_empty()
	_fight.goto(WritingBoss.Phase.ENCOUNTER)
	_fight._process(0.0)
	assert_bool(mumble.visible).is_false()


# --- Pause und Verlassen (FightFrame, ADR 0040 Punkt 10) --------------------------------

## Nach Vorwärmen und Einzoomen; Verlassen bleibt in der Szene.
func _settle() -> FightFrame:
	var frame := _fight.get_node("%Frame") as FightFrame
	frame.on_leave = func() -> void: pass
	var until := Time.get_ticks_msec() + 5000
	while (frame.is_warming() or frame.scene_zoom.is_running()) and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	return frame


## Im Schreibfeld ist ein bares P ein Buchstabe; Strg+P pausiert.
func test_bare_p_types_in_the_text() -> void:
	_build()
	var frame := await _settle()
	_press("Encounter", "ActionButton")
	_press("Reading", "WriteButton")
	(_fight.get_node("%Writing").get_node("%TextEdit") as TextEdit).grab_focus()
	assert_bool(_fight.is_typing()).is_true()
	frame.pause_overlay.toggle_requested.emit(true)
	assert_bool(get_tree().paused).is_false()
	frame.pause_overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_true()
	assert_bool(frame.pause_overlay.is_shown()).is_true()


## Während The Rambler urteilt: keine Pause, keine Einstellungen.
func test_the_judgement_locks_pause_and_settings() -> void:
	_build()
	var frame := await _settle()
	_write_and_submit(GOOD)
	assert_bool(_fight.is_busy()).is_true()
	frame.pause_overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_false()
	assert_bool(SettingsOverlay.open()).is_false()


## Verlassen mit Text fragt nach; die Rückfrage hält den Baum an.
func test_leaving_with_text_asks_first() -> void:
	_build()
	var frame := await _settle()
	_press("Encounter", "ActionButton")
	_press("Reading", "WriteButton")
	_type("Writing", "In the story")
	(_fight.get_node("%BackButton") as Button).pressed.emit()
	assert_bool(frame.is_asking()).is_true()
	assert_bool(get_tree().paused).is_true()
	(frame.confirm.get_node("%ActionButton") as Button).pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_bool(frame.is_leaving()).is_true()
