extends GdUnitTestSuite
## Die Einstellungen über jedem Screen (ADR 0039): F10 öffnet und schließt, dahinter kommt
## nichts an, und danach ist alles wie vorher. Tasten gehen durch den echten Viewport.
## Der Kampf läuft mit leerem Pool wie in battle_pause_test; nichts wird gespeichert.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
const NO_MATCH_TAG := "kein-tag-mit-diesem-namen"
const LINK_SCENE := "res://scenes/ui/settings_link.tscn"
const BUTTON_SCENES := ["res://scenes/ui/wave_stats.tscn",
		"res://scenes/ui/session_setup.tscn", "res://scenes/ui/test_prep.tscn",
		"res://scenes/ui/book_map.tscn",
		"res://scenes/ui/area_map.tscn", "res://scenes/ui/book_select.tscn"]
## Kämpfe: das Zahnrad steht in der Pause (PauseOverlay unter FightFrame).
const FIGHT_SCENES := ["res://scenes/battle/fight.tscn", "res://scenes/battle/boss_fight.tscn",
		"res://scenes/battle/writing_boss.tscn"]
const PAUSE_SCENE := "res://scenes/ui/pause_overlay.tscn"


## Ein Screen, der mitschreibt, was bei ihm ankommt.
class Probe:
	extends Control
	var got: Array = []
	var edit := LineEdit.new()

	func _init() -> void:
		add_child(edit)

	func _input(event: InputEvent) -> void:
		got.append(event)

	func _unhandled_input(event: InputEvent) -> void:
		got.append(event)


var _tags: PackedStringArray
var _scope: PackedStringArray
var _standstill := false
var _quality := GraphicsQuality.Level.FINE
var _fight: Fight


func before_test() -> void:
	_tags = UserSettings.selected_tags()
	_scope = UserSettings.selected_scope()
	_standstill = UserSettings.typing_standstill()
	_quality = UserSettings.graphics_quality()


func after_test() -> void:
	SettingsOverlay.close()
	UserSettings.set_selected_tags(_tags)
	UserSettings.set_selected_scope(_scope)
	UserSettings.set_typing_standstill(_standstill)
	UserSettings.set_graphics_quality(_quality)
	get_tree().paused = false


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		get_tree().root.push_input(key)


func _probe(in_run := false, may_open := Callable()) -> Probe:
	var probe: Probe = auto_free(Probe.new())
	add_child(probe)
	SettingsOverlay.attach(probe, may_open, in_run)
	return probe


## Die WaveForm im Gerüst nach Vorwärmen und Zoom, mit einer von Hand geöffneten Welle;
## das Gerüst steht danach in `_fight`.
func _battle() -> WaveForm:
	UserSettings.set_selected_scope(PackedStringArray([]))
	UserSettings.set_selected_tags(PackedStringArray([NO_MATCH_TAG]))
	RunRequest.start_expert()
	_fight = auto_free((load(FIGHT_SCENE) as PackedScene).instantiate())
	add_child(_fight)
	var until := Time.get_ticks_msec() + 5000
	while (_fight.frame.is_warming() or _fight.frame.scene_zoom.is_running()) \
			and Time.get_ticks_msec() < until:
		if not _fight.frame.is_warming():
			_fight.frame.scene_zoom.skip()
		await get_tree().process_frame
	_fight.set("_in_wave", true)
	_fight.frame.set_active(true)
	var battle := _fight.form as WaveForm
	battle.set("_finished", false)
	battle.set_input_enabled(true)
	return battle


func test_f10_opens_and_closes() -> void:
	_probe()
	_press(KEY_F10)
	assert_bool(SettingsOverlay.is_open()).is_true()
	assert_bool(get_tree().paused).is_false()
	_press(KEY_F10)
	assert_bool(SettingsOverlay.is_open()).is_false()


func test_without_a_screen_nothing_opens() -> void:
	var probe := _probe()
	remove_child(probe)
	_press(KEY_F10)
	assert_bool(SettingsOverlay.is_open()).is_false()


func test_a_busy_screen_keeps_it_shut() -> void:
	_probe(false, func() -> bool: return false)
	_press(KEY_F10)
	assert_bool(SettingsOverlay.is_open()).is_false()


func test_no_key_reaches_the_screen_behind() -> void:
	var probe := _probe(true)
	_press(KEY_F10)
	probe.got.clear()
	for code: Key in [KEY_P, KEY_ENTER, KEY_TAB, KEY_ESCAPE]:
		_press(code)
	# Das Loslassen von Esc kommt schon nach dem Schließen.
	assert_array(probe.got.filter(func(e: InputEvent) -> bool: return e.is_pressed())).is_empty()
	assert_bool(SettingsOverlay.is_open()).is_false()
	_press(KEY_P)
	assert_array(probe.got).is_not_empty()


func test_text_caret_selection_and_focus_survive() -> void:
	var probe := _probe(true)
	probe.edit.text = "Antwort"
	probe.edit.grab_focus()
	probe.edit.edit()
	probe.edit.select(1, 4)
	probe.edit.caret_column = 4
	_press(KEY_F10)
	assert_bool(probe.edit.has_focus()).is_false()
	_press(KEY_X)
	_press(KEY_F10)
	assert_bool(probe.edit.has_focus()).is_true()
	assert_bool(probe.edit.is_editing()).is_true()
	assert_str(probe.edit.text).is_equal("Antwort")
	assert_str(probe.edit.get_selected_text()).is_equal("ntw")
	assert_int(probe.edit.caret_column).is_equal(4)
	assert_bool(probe.edit.deselect_on_focus_loss_enabled).is_true()


func test_a_run_stands_still_and_goes_on() -> void:
	_probe(true)
	_press(KEY_F10)
	assert_bool(get_tree().paused).is_true()
	_press(KEY_ESCAPE)
	assert_bool(get_tree().paused).is_false()


func test_a_screen_that_leaves_takes_the_window_along() -> void:
	var probe := _probe(true)
	_press(KEY_F10)
	remove_child(probe)
	assert_bool(SettingsOverlay.is_open()).is_false()
	assert_bool(get_tree().paused).is_false()


func test_focus_given_behind_the_window_waits_for_its_end() -> void:
	var probe := _probe(true)
	_press(KEY_F10)
	SettingsOverlay.give_focus(probe.edit)
	assert_bool(probe.edit.has_focus()).is_false()
	_press(KEY_F10)
	assert_bool(probe.edit.has_focus()).is_true()


## F10 und Esc gehören der Rückfrage, solange sie offen ist.
func test_an_open_question_keeps_the_window() -> void:
	_probe()
	_press(KEY_F10)
	var window: Control = SettingsOverlay.get("_window")
	var dialog := window.get_node("%ResetDialog") as ConfirmDialog
	(window.get_node("%ResetButton") as Button).pressed.emit()
	_press(KEY_F10)
	assert_bool(dialog.visible).is_true()
	_press(KEY_ESCAPE)
	assert_bool(dialog.visible).is_false()
	assert_bool(SettingsOverlay.is_open()).is_true()


func test_the_savegame_is_locked_during_a_run_and_says_why() -> void:
	_probe(true)
	_press(KEY_F10)
	var window: Control = SettingsOverlay.get("_window")
	for path: String in ["%ResetButton", "%SaveImport"]:
		assert_bool((window.get_node(path) as Button).disabled).is_true()
	for path: String in ["%ResetNote", "%SaveNote"]:
		assert_str((window.get_node(path) as Label).text).contains("solange ein Kampf läuft")


func test_outside_a_run_the_savegame_is_free() -> void:
	_probe()
	_press(KEY_F10)
	var window: Control = SettingsOverlay.get("_window")
	assert_bool((window.get_node("%ResetButton") as Button).disabled).is_false()
	assert_bool((window.get_node("%SaveImport") as Button).disabled).is_false()


## Jeder Screen trägt den Knopf; Kämpfe haben ihn in der Pause (FightFrame), das Gerüst auch
## im Abschluss.
func test_every_screen_has_a_button() -> void:
	for path: String in BUTTON_SCENES:
		var state := (load(path) as PackedScene).get_state()
		var links := 0
		for i in state.get_node_count():
			var part := state.get_node_instance(i)
			if part != null and part.resource_path == LINK_SCENE:
				links += 1
		assert_int(links).override_failure_message(path).is_equal(1)


func test_every_fight_has_the_pause() -> void:
	for path: String in FIGHT_SCENES:
		var state := (load(path) as PackedScene).get_state()
		var frame_paths := {}
		var pauses := 0
		for i in state.get_node_count():
			var part := state.get_node_instance(i)
			if part != null and part.resource_path == PAUSE_SCENE:
				pauses += 1
			if state.get_node_name(i) == &"Frame":
				for p in state.get_node_property_count(i):
					frame_paths[state.get_node_property_name(i, p)] = state.get_node_property_value(i, p)
		assert_int(pauses).override_failure_message(path).is_equal(1)
		for key in ["pause_overlay", "confirm", "scene_zoom", "pause_button"]:
			assert_bool(frame_paths.has(key)).override_failure_message(path + " " + key).is_true()


func test_the_wave_resumes_without_counting_the_time() -> void:
	var battle := await _battle()
	var monster: Node = auto_free((load("res://scenes/entities/monster.tscn") as PackedScene).instantiate())
	monster.set("spawned_at_ms", 1000)
	(battle.get("_active") as Array).append(monster)
	_press(KEY_F10)
	assert_bool(SettingsOverlay.is_open()).is_true()
	assert_bool(battle.get_node("UI/AnswerInput").can_process()).is_false()
	OS.delay_msec(60)
	_press(KEY_ESCAPE)
	(battle.get("_active") as Array).clear()
	assert_int(monster.get("spawned_at_ms")).is_between(1060, 4000)
	assert_bool(get_tree().paused).is_false()
	assert_bool((_fight.get_node("%LeaveConfirm") as Control).visible).is_false()
	assert_bool(battle.get_node("UI/AnswerInput").can_process()).is_true()


## Die Pause des Spielers bleibt und rechnet die Zeit allein ab.
func test_the_players_pause_survives() -> void:
	var battle := await _battle()
	assert_object(battle).is_not_null()
	var overlay := _fight.get_node("%PauseOverlay") as PauseOverlay
	overlay.toggle_requested.emit(false)
	(overlay.get_node("%SettingsButton") as Button).pressed.emit()
	assert_bool(SettingsOverlay.is_open()).is_true()
	_press(KEY_ESCAPE)
	assert_bool(SettingsOverlay.is_open()).is_false()
	assert_bool(get_tree().paused).is_true()
	assert_bool(overlay.is_shown()).is_true()
	assert_bool(overlay.can_process()).is_true()


func test_the_standstill_applies_on_closing() -> void:
	UserSettings.set_typing_standstill(false)
	var battle := await _battle()
	var slow := battle.get("_slow_motion") as SlowMotion
	assert_float(slow.factor).is_greater(0.0)
	_press(KEY_F10)
	UserSettings.set_typing_standstill(true)
	_press(KEY_F10)
	assert_float(slow.factor).is_equal(0.0)


## Die stehende Landschaft folgt der Grafikstufe, in beide Richtungen.
func test_the_scenery_follows_the_graphics_level() -> void:
	UserSettings.set_graphics_quality(GraphicsQuality.Level.FINE)
	var battle := await _battle()
	var world := battle.get_node("WorldEnvironment") as WorldEnvironment
	var decor := (battle.get("_scenery") as BattleScenery).get("_decor") as Node3D
	var glow := world.environment.glow_enabled
	var tufts := decor.has_node("Tufts")
	UserSettings.set_graphics_quality(GraphicsQuality.Level.FAST)
	assert_bool(world.environment.glow_enabled).is_false()
	assert_bool(decor.has_node("Tufts")).is_false()
	assert_array(decor.find_children("*", "OmniLight3D", true, false) \
			.filter(func(l: Node) -> bool: return not l.is_queued_for_deletion())).is_empty()
	UserSettings.set_graphics_quality(GraphicsQuality.Level.FINE)
	assert_bool(world.environment.glow_enabled).is_equal(glow)
	assert_bool(decor.has_node("Tufts")).is_equal(tufts)
