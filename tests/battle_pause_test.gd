extends GdUnitTestSuite
## Pause im Wellenkampf (Gerüst `Fight` mit `WaveForm`): Strg+P überall, das bare P nur bei
## geschlossener Eingabe, dazu der Knopf neben der Eingabe; „Weiter“ im Pausenbild setzt fort. Die Pause hält den Baum an und
## nimmt die Eingabe weg; „Schnell auflösen“ lässt weder Pause noch Esc zu.
##
## Gefahren wird der Kampf mit einem leeren Pool (wie battle_start_gate_test): so startet
## keine Welle, und nichts landet im Lernstand des Entwicklungsprofils. Der Test öffnet die
## Welle danach von Hand (`_open_wave`), damit die Pause überhaupt erlaubt ist.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
const NO_MATCH_TAG := "kein-tag-mit-diesem-namen"

var _tags: PackedStringArray
var _scope: PackedStringArray


func before_test() -> void:
	_tags = UserSettings.selected_tags()
	_scope = UserSettings.selected_scope()
	UserSettings.set_selected_scope(PackedStringArray([]))
	UserSettings.set_selected_tags(PackedStringArray([NO_MATCH_TAG]))


func after_test() -> void:
	UserSettings.set_selected_tags(_tags)
	UserSettings.set_selected_scope(_scope)
	get_tree().paused = false


## Das Gerüst nach Vorwärmen und Zoom, mit einer von Hand geöffneten Welle.
func _fight() -> Fight:
	var runner := scene_runner(FIGHT_SCENE)
	await runner.simulate_frames(2)
	var fight := runner.scene() as Fight
	var until := Time.get_ticks_msec() + 5000
	while (fight.frame.is_warming() or fight.frame.scene_zoom.is_running()) \
			and Time.get_ticks_msec() < until:
		if not fight.frame.is_warming():
			fight.frame.scene_zoom.skip()
		await get_tree().process_frame
	_open_wave(fight)
	return fight


static func _open_wave(fight: Fight) -> void:
	fight.set("_in_wave", true)
	fight.frame.set_active(true)
	fight.form.set("_finished", false)
	fight.form.set_input_enabled(true)


func _overlay(fight: Fight) -> PauseOverlay:
	return fight.get_node("%PauseOverlay") as PauseOverlay


func _input_of(fight: Fight) -> LineEdit:
	return fight.form.get_node("UI/AnswerInput") as LineEdit


func _key(ctrl: bool) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_P
	key.pressed = true
	key.ctrl_pressed = ctrl
	return key


func _enter() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	return key


func test_ctrl_p_pauses_and_resumes() -> void:
	var fight := await _fight()
	var overlay := _overlay(fight)
	var input := _input_of(fight)
	assert_bool(input.visible).is_true()
	overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_true()
	assert_bool(overlay.is_shown()).is_true()
	assert_bool(input.visible).is_false()
	overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_false()
	assert_bool(overlay.is_shown()).is_false()
	assert_bool(input.visible).is_true()


## Bei geschlossener Eingabe pausiert das bare P, auch in der Iso-Sicht (ADR 0016).
func test_bare_p_pauses_while_the_input_is_closed() -> void:
	var fight := await _fight()
	_overlay(fight).toggle_requested.emit(true)
	assert_bool(get_tree().paused).is_true()


## In der offenen Eingabe ist das „p“ ein Buchstabe der Antwort (FightForm.is_typing).
func test_bare_p_types_while_the_input_is_open() -> void:
	var fight := await _fight()
	_input_of(fight).call("_input", _enter())
	assert_bool(fight.form.is_typing()).is_true()
	_overlay(fight).toggle_requested.emit(true)
	assert_bool(get_tree().paused).is_false()
	_overlay(fight).toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_true()


func test_the_button_pauses() -> void:
	var fight := await _fight()
	(fight.get_node("%PauseButton") as Button).pressed.emit()
	assert_bool(get_tree().paused).is_true()
	assert_bool(_overlay(fight).is_shown()).is_true()


## Mit der Maus allein: „Weiter" im Pausenbild setzt fort und gibt die Eingabe zurück.
func test_the_resume_button_resumes() -> void:
	var fight := await _fight()
	var overlay := _overlay(fight)
	overlay.toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_true()
	(overlay.get_node("%ResumeButton") as Button).pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_bool(overlay.is_shown()).is_false()
	assert_bool(_input_of(fight).visible).is_true()


## Keine Pause über eine Feier hinweg: deren Ende gäbe den Baum frei und nähme die Pause mit.
func test_no_pause_while_the_tree_is_already_paused() -> void:
	var fight := await _fight()
	get_tree().paused = true
	_overlay(fight).toggle_requested.emit(false)
	assert_bool(_overlay(fight).is_shown()).is_false()


func test_the_key_reaches_the_overlay() -> void:
	var fight := await _fight()
	var overlay := _overlay(fight)
	var got: Array = []
	overlay.toggle_requested.connect(func(bare: bool) -> void: got.append(bare))
	overlay._input(_key(true))
	overlay._input(_key(false))
	assert_array(got).contains_exactly([false, true])


## Im Zeitraffer läuft die Welle ohne Halt aus: keine Pause, keine Einstellungen, und Esc
## fragt nicht, die Welle kommt gleich am Abschluss an.
func test_fast_resolve_locks_pause_and_escape() -> void:
	var fight := await _fight()
	fight.form.set("_fast_resolving", true)
	assert_bool(fight.form.is_busy()).is_true()
	_overlay(fight).toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_false()
	fight._ask_leave()
	assert_bool((fight.get_node("%LeaveConfirm") as ConfirmDialog).visible).is_false()
	assert_bool(fight.frame.is_leaving()).is_false()
	assert_bool(fight.frame.may_open_settings()).is_false()
	fight.form.set("_fast_resolving", false)


## Die Rückfrage zum Zeitraffer ebenso: sie läuft, während das Spiel weiterläuft.
func test_the_fast_resolve_question_locks_the_pause() -> void:
	var fight := await _fight()
	(fight.form.get_node("UI/FastResolveConfirm") as ConfirmDialog).visible = true
	_overlay(fight).toggle_requested.emit(false)
	assert_bool(get_tree().paused).is_false()
	(fight.form.get_node("UI/FastResolveConfirm") as ConfirmDialog).visible = false


## Das Debug-Panel liegt über der Pause und bleibt darin bedienbar; nur die Feier wartet,
## sie gäbe am Ende den Baum frei.
func test_the_debug_panel_works_during_the_pause() -> void:
	var fight := await _fight()
	var panel := fight.form.get_node_or_null("UI/DebugLayer/DebugPanel") as Control
	if panel == null:
		return
	var overlay := _overlay(fight)
	assert_int((panel.get_parent() as CanvasLayer).layer) \
			.is_greater(overlay.get_canvas_layer_node().layer)
	overlay.toggle_requested.emit(false)
	assert_bool(panel.can_process()).is_true()
	panel.celebration_requested.emit(false)
	assert_bool(get_tree().paused).is_true()
	assert_bool(overlay.is_shown()).is_true()


## Ein Stocken des Spiels pausiert mit Hinweis; die gestockte Zeit zählt nicht als Bedenkzeit.
func test_a_stall_pauses_with_a_note() -> void:
	var fight := await _fight()
	EventBus.frame_stalled.emit(800)
	assert_bool(get_tree().paused).is_true()
	assert_bool(_overlay(fight).is_shown()).is_true()
