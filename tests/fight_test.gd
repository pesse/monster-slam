extends GdUnitTestSuite
## Das Gerüst (scenes/battle/fight.tscn, ADR 0040) mit einer Form zum Testen: Plätze, Pause,
## Verlassen mit Rückfrage, Abschluss über WaveStats und die Lauf- und Wellensignale.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
## Der Rastplatz der Tests (RunSave).
const PROFILE := "zz-fight-rest"


## Eine Form ohne Bühne: was sie meldet, bestimmt der Test.
class TestForm extends FightForm:
	var input_on := false
	var started: Array[int] = []
	var open := {"correct": 0, "missed": 0, "score": 0, "xp": 0, "damaged": false, "played": [],
			"remaining": 5, "total": 5}
	var tier := 0
	var shown: Array = []
	var carries: Array = []
	var run_carry_out := {}
	var run_carry_in := {}
	var header := Label.new()
	var bar := Button.new()
	var choice := Label.new()

	func describe() -> Dictionary:
		return FightKinds.RAMPART

	func fortress_tier() -> int:
		return tier

	func show_fortress(new_tier: int, grown_hp: int) -> void:
		shown.append([new_tier, grown_hp])

	func start_run(_bonuses: Dictionary, carry: Dictionary) -> bool:
		run_carry_in = carry
		return true

	func run_carry() -> Dictionary:
		return run_carry_out

	func warm_up() -> void:
		pass

	func zoom(_factor: float) -> void:
		pass

	func start_wave(number: int, carry: Dictionary) -> void:
		started.append(number)
		carries.append(carry)
		GameState.current_wave = "test_%d" % number

	func set_input_enabled(on: bool) -> void:
		input_on = on

	func open_wave() -> Dictionary:
		return open.duplicate()

	func presentation() -> Dictionary:
		return {"missed_name": "Daneben"}

	func slot_content(slot: StringName) -> Control:
		match slot:
			SLOT_HEADER:
				return header
			SLOT_INPUT_BAR:
				return bar
			SLOT_NEXT_WAVE:
				return choice
		return null


var _fight: Fight
var _form: TestForm
var _seen: Array[String] = []
var _args := {}
var _taps := {}


func before_test() -> void:
	_seen.clear()
	_args.clear()


func after_test() -> void:
	for id: String in _taps:
		EventBus.disconnect(id, _taps[id])
	_taps.clear()
	get_tree().paused = false
	if is_instance_valid(_fight):
		_fight.free()
	DirAccess.remove_absolute(RunSave.path(PROFILE))
	RunRequest.start_expert()
	GameState.reset()


func _build(book := false, tier := 0) -> void:
	_form = TestForm.new()
	_form.tier = tier
	_fight = load(FIGHT_SCENE).instantiate()
	_fight.form = _form
	_fight.auto_start = false
	_fight.book_results = book
	_fight.profile = PROFILE
	add_child(_fight)
	_fight.begin()


func _stats() -> PanelContainer:
	return _fight.get_node("%WaveStats")


func _listen() -> void:
	for id in ["run_started", "wave_started", "wave_cleared", "run_ended", "run_suspended",
			"run_resumed"]:
		var tap := func(a = null, b = null, _c = null) -> void:
			_seen.append(id)
			_args[id] = [a, b]
		_taps[id] = tap
		EventBus.connect(id, tap)


func test_the_form_sits_below_the_frame_ui() -> void:
	_build()
	assert_object(_fight.get_child(0)).is_same(_form)
	assert_array(_form.started).contains_exactly([1])
	assert_bool(_form.input_on).is_true()


## Die Beiträge der Form hängen in den Plätzen des Gerüsts, nicht in der Form.
func test_the_slots_hold_the_contributions_of_the_form() -> void:
	_build()
	assert_object(_form.header.get_parent()).is_same(_fight.get_node("%HeaderSlot"))
	assert_object(_form.bar.get_parent()).is_same(_fight.get_node("%BarSlot"))
	assert_object(_form.choice.get_parent()).is_same(_stats().get_node("%NextChoice"))
	assert_bool((_fight.get_node("%HeaderSlot") as Control).visible).is_true()


func test_p_pauses_and_resumes_the_wave() -> void:
	_build()
	var overlay: PauseOverlay = _fight.get_node("%PauseOverlay")
	overlay.toggle_requested.emit(true)
	assert_bool(_fight.is_paused()).is_true()
	assert_bool(get_tree().paused).is_true()
	assert_bool(overlay.is_shown()).is_true()
	assert_bool(_form.input_on).is_false()
	overlay.toggle_requested.emit(false)
	assert_bool(_fight.is_paused()).is_false()
	assert_bool(get_tree().paused).is_false()
	assert_bool(overlay.is_shown()).is_false()
	assert_bool(_form.input_on).is_true()


func test_the_pause_button_pauses_too() -> void:
	_build()
	(_fight.get_node("%PauseButton") as Button).pressed.emit()
	assert_bool(_fight.is_paused()).is_true()
	(_fight.get_node("%PauseButton") as Button).pressed.emit()
	assert_bool(_fight.is_paused()).is_false()


## Kein Pausieren zwischen den Wellen: der Abschluss wartet ohnehin.
func test_there_is_no_pause_at_the_wave_end() -> void:
	_build()
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	(_fight.get_node("%PauseOverlay") as PauseOverlay).toggle_requested.emit(true)
	assert_bool(_fight.is_paused()).is_false()
	assert_bool((_fight.get_node("%InputBar") as Control).visible).is_false()


## Eine Welle, die noch nichts gebucht hat, verlässt man ohne Frage.
func test_leaving_an_untouched_wave_asks_nothing() -> void:
	_build()
	_fight._ask_leave()
	assert_bool((_fight.get_node("%LeaveConfirm") as Control).visible).is_false()
	assert_bool(_fight.frame.is_leaving()).is_true()


func test_leaving_a_booked_wave_asks_first() -> void:
	_build()
	_form.open["missed"] = 1
	_fight._ask_leave()
	var confirm: ConfirmDialog = _fight.get_node("%LeaveConfirm")
	assert_bool(confirm.visible).is_true()
	assert_bool(_form.input_on).is_false()
	assert_bool(_fight.frame.is_leaving()).is_false()
	(confirm.get_node("%CancelButton") as Button).pressed.emit()
	assert_bool(_form.input_on).is_true()
	_fight._ask_leave()
	(confirm.get_node("%ActionButton") as Button).pressed.emit()
	assert_bool(_fight.frame.is_leaving()).is_true()
	assert_bool((_fight.get_node("SceneZoom") as SceneZoom).is_running()).is_true()


## Esc in der Pause fragt genauso; ein Abbruch lässt die Pause stehen.
func test_esc_in_the_pause_asks_and_cancel_keeps_the_pause() -> void:
	_build()
	_form.open["correct"] = 2
	var overlay: PauseOverlay = _fight.get_node("%PauseOverlay")
	overlay.toggle_requested.emit(true)
	overlay.leave_requested.emit()
	var confirm: ConfirmDialog = _fight.get_node("%LeaveConfirm")
	assert_bool(confirm.visible).is_true()
	(confirm.get_node("%CancelButton") as Button).pressed.emit()
	assert_bool(_fight.is_paused()).is_true()
	assert_bool(_form.input_on).is_false()
	overlay.toggle_requested.emit(true)
	assert_bool(_form.input_on).is_true()


func test_a_won_wave_ends_in_wave_stats() -> void:
	_build()
	_form.open = {"correct": 4, "missed": 1, "score": 120, "xp": 9, "damaged": true, "played": []}
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	assert_bool(_stats().visible).is_true()
	assert_bool(_form.input_on).is_false()
	assert_array(_stats().line_texts()).contains(
			["Richtig besiegt: 4 von 5", "Daneben: 1", "Erfahrung: +9 XP"])
	assert_bool((_stats().get_node("%NextChoice") as Control).is_visible_in_tree()).is_false()
	# Weiter zur zweiten Stufe: dort steht die Wahl der Form und der Start.
	(_stats().get_node("%ResultContinue") as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool((_stats().get_node("%NextChoice") as Control).visible).is_true()
	assert_bool((_stats().get_node("%StartButton") as Control).visible).is_true()
	_stats().next_wave_requested.emit()
	assert_array(_form.started).contains_exactly([1, 2])
	assert_int(_fight.wave).is_equal(2)
	assert_bool(_stats().visible).is_false()
	assert_bool(_form.input_on).is_true()


func test_a_fallen_fortress_ends_in_wave_stats() -> void:
	_build()
	_form.fortress_fell.emit(_form.open_wave())
	await get_tree().process_frame
	assert_bool(_stats().visible).is_true()
	assert_bool(_fight.over()).is_true()
	assert_str((_stats().get_node("%DefeatLabel") as Label).text).is_equal(_stats().DEFEAT_TEXT)


## Das Gerüst meldet Lauf und Wellen mit der Beschreibung der Form, `run_ended` einmal.
func test_the_frame_sends_run_and_wave_signals() -> void:
	_listen()
	_build(true)
	_form.open["correct"] = 3
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	_stats().next_wave_requested.emit()
	_form.fortress_fell.emit(_form.open_wave())
	await get_tree().process_frame
	_fight.free()
	assert_array(_seen).contains_exactly(["run_started", "wave_started", "wave_cleared",
			"wave_started", "run_ended"])
	assert_dict(_args["run_started"][0]).is_equal(FightKinds.RAMPART)
	assert_str(str(_args["wave_cleared"][0])).is_equal("test_1")
	assert_int(int(_args["wave_cleared"][1]["correct"])).is_equal(3)
	assert_str(str(_args["wave_cleared"][1]["kind"])).is_equal("rampart")
	assert_int(int(_args["run_ended"][0]["wave_reached"])).is_equal(2)
	assert_bool(bool(_args["run_ended"][0]["last_wave_won"])).is_false()
	SaveCoordinator.discard_uncommitted()
	SessionLog.reload()


func test_without_booking_there_are_no_signals() -> void:
	_listen()
	_build()
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	_fight.free()
	assert_array(_seen).is_empty()


# --- Rasten und Fortsetzen (ADR 0020, ADR 0040 Punkt 7) ---------------------------------

## Ein Lauf von der Karte über Teil 1 einer erfundenen Unit.
func _map_level() -> Dictionary:
	return MapLevel.combine(MapLevel.levels_for("zz_book", 1, 2), ["t1"])


## Gewinnt die laufende Welle und geht zur nächsten.
func _win_wave() -> void:
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	_stats().next_wave_requested.emit()


func _confirm() -> ConfirmDialog:
	return _fight.get_node("%LeaveConfirm")


func _saved() -> Dictionary:
	return RunSave.of_unit("zz_book", 1, PROFILE)


func test_stage_two_rests_a_run_from_the_map() -> void:
	RunRequest.start_level(_map_level())
	_build()
	_form.run_carry_out = {"difficulty": 4}
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	assert_str((_stats().get_node("%MenuButton") as Button).text).is_equal(_stats().REST_TEXT)
	_stats().back_to_menu_requested.emit()
	var state := _saved()
	assert_int(int(state["next_wave"])).is_equal(2)
	assert_int(int(state["difficulty"])).is_equal(4)
	assert_bool(state.has("wave")).is_false()
	assert_array(state["level"]["keys"]).is_equal(["t1"])


func test_a_fallen_fortress_rests_nothing() -> void:
	RunRequest.start_level(_map_level())
	_build()
	_form.fortress_fell.emit(_form.open_wave())
	await get_tree().process_frame
	_stats().back_to_menu_requested.emit()
	assert_dict(_saved()).is_empty()


## Expertenmodus, Testvorbereitung: Stufe 2 führt zurück, ohne zu rasten.
func test_a_run_without_a_map_level_does_not_rest() -> void:
	_build()
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	assert_str((_stats().get_node("%MenuButton") as Button).text).is_not_equal(_stats().REST_TEXT)
	_stats().back_to_menu_requested.emit()
	assert_bool(FileAccess.file_exists(RunSave.path(PROFILE))).is_false()


## In der ersten Welle eines frischen Laufs gibt es nichts zu rasten: Esc fragt höchstens,
## ob man die gebuchte Welle verlassen will.
func test_escape_in_the_first_wave_does_not_rest() -> void:
	RunRequest.start_level(_map_level())
	_build()
	_fight._ask_leave()
	assert_bool(_confirm().visible).is_false()
	assert_bool(_fight.frame.is_leaving()).is_true()
	assert_dict(_saved()).is_empty()


func test_escape_from_the_second_wave_asks_to_rest() -> void:
	RunRequest.start_level(_map_level())
	_build()
	await _win_wave()
	_form.open = {"correct": 2, "missed": 1, "score": 40, "xp": 7, "damaged": true,
			"played": [{"learnable_id": "x", "prompt": "Frage", "leaked": true}],
			"remaining": 3, "total": 6}
	_fight._ask_leave()
	assert_bool(_confirm().visible).is_true()
	assert_str((_confirm().get_node("%Title") as Label).text).is_equal(Fight.REST_TITLE)
	assert_str((_confirm().get_node("%Body") as Label).text).contains("übrigen 3 Monstern")
	assert_bool(get_tree().paused).is_true()
	assert_bool(_form.input_on).is_false()
	# Vorgabe ist Weiterspielen.
	(_confirm().get_node("%CancelButton") as Button).pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_form.input_on).is_true()
	assert_dict(_saved()).is_empty()
	_fight._ask_leave()
	(_confirm().get_node("%ActionButton") as Button).pressed.emit()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_fight.frame.is_leaving()).is_true()
	var state := _saved()
	assert_int(int(state["next_wave"])).is_equal(2)
	# Wie gespeichert: JSON macht aus Zahlen Floats.
	var expected: Dictionary = JSON.parse_string(JSON.stringify({"remaining": 3, "total": 6,
			"correct": 2, "leaked": 1, "score_gained": 40, "xp": 7,
			"level_at_start": PlayerLevel.level, "fortress_tier": 0,
			"played": [{"learnable_id": "x", "prompt": "Frage", "leaked": true}]}))
	assert_dict(state["wave"]).is_equal(expected)


func _rest_button() -> Button:
	return _fight.get_node("%PauseOverlay").get_node("%RestButton") as Button


## Die Pause bietet „Rasten“ an, schon in der ersten Welle; der Knopf rastet ohne Rückfrage
## mit der angefangenen Welle.
func test_the_pause_offers_to_rest_a_run_from_the_map() -> void:
	RunRequest.start_level(_map_level())
	_build()
	_form.open = {"correct": 1, "missed": 0, "score": 10, "xp": 3, "damaged": false,
			"played": [], "remaining": 4, "total": 5}
	assert_bool(_fight.frame.toggle_pause()).is_true()
	assert_bool(_rest_button().visible).is_true()
	_rest_button().pressed.emit()
	assert_bool(_confirm().visible).is_false()
	assert_bool(_fight.frame.is_leaving()).is_true()
	assert_bool(get_tree().paused).is_false()
	var state := _saved()
	assert_int(int(state["next_wave"])).is_equal(1)
	assert_int(int(state["wave"]["remaining"])).is_equal(4)


## Expertenmodus und Testvorbereitung rasten nicht: kein Knopf in der Pause.
func test_the_pause_offers_no_rest_without_a_map_level() -> void:
	_build()
	_form.open = {"remaining": 4, "total": 5}
	assert_bool(_fight.frame.toggle_pause()).is_true()
	assert_bool(_rest_button().visible).is_false()


## Läuft die Welle schon aus, kommt gleich Stufe 2 und rastet dort.
func test_escape_in_a_wave_running_out_does_nothing() -> void:
	RunRequest.start_level(_map_level())
	_build()
	await _win_wave()
	_form.open["remaining"] = 0
	_fight._ask_leave()
	assert_bool(_confirm().visible).is_false()
	assert_bool(_fight.frame.is_leaving()).is_false()


## Zwischen den Wellen rastet Stufe 2; Esc verwirft den Lauf dort nicht.
func test_escape_between_waves_keeps_the_run() -> void:
	RunRequest.start_level(_map_level())
	_build()
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	_fight._ask_leave()
	assert_bool(_fight.frame.is_leaving()).is_false()


## Fortsetzen nimmt die angefangene Welle, wie sie gespeichert wurde (über JSON), und
## verbraucht den Stand.
func test_a_resumed_run_continues_the_open_wave() -> void:
	var level := _map_level()
	RunSave.store(RunSave.build(level, 4, 3, {"fortress_health": 40, "fortress_armor": 2,
			"score": 100}, 1000, 2000, {"remaining": 2, "total": 6, "correct": 3, "leaked": 1,
			"score_gained": 50, "xp": 9, "level_at_start": 1, "fortress_tier": 0,
			"played": [{"learnable_id": "x", "leaked": true}]}), PROFILE)
	RunRequest.start_level(level, _saved())
	_form = TestForm.new()
	_fight = load(FIGHT_SCENE).instantiate()
	_fight.form = _form
	_fight.auto_start = false
	_fight.profile = PROFILE
	_fight.book_results = false
	add_child(_fight)
	_fight.begin()
	assert_dict(_saved()).is_empty()
	assert_int(_fight.wave).is_equal(4)
	assert_array(_form.started).contains_exactly([4])
	assert_int(int(_form.run_carry_in["difficulty"])).is_equal(3)
	assert_dict(_form.carries[0]).is_equal({"remaining": 2, "total": 6, "correct": 3,
			"missed": 1, "score": 50, "xp": 9, "damaged": true,
			"played": [{"learnable_id": "x", "leaked": true}]})
	assert_int(GameState.fortress_health).is_equal(40)
	assert_int(GameState.score).is_equal(100)
	assert_int(GameState.wave_resolved).is_equal(4)
	_fight._ask_leave()
	assert_str((_confirm().get_node("%Title") as Label).text).is_equal(Fight.REST_TITLE)


## Die gerastete Welle beginnt mit ihrer alten Stufe; der Ausbau kommt an ihrem Ende.
func test_a_resumed_wave_starts_with_its_old_tier() -> void:
	var level := _map_level()
	RunSave.store(RunSave.build(level, 3, 1, {"fortress_health": 90}, 1000, 2000,
			{"remaining": 2, "total": 5, "fortress_tier": 1}), PROFILE)
	RunRequest.start_level(level, _saved())
	_build(false, 3)
	assert_array(_form.shown[0]).is_equal([1, 0])
	var max_health := GameState.fortress_max_health
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	var bonus := FortressTier.health_bonus(2)
	assert_array(_form.shown[1]).is_equal([3, bonus])
	assert_int(GameState.fortress_max_health).is_equal(max_health + bonus)


func test_the_fortress_grows_at_the_wave_boundary() -> void:
	_build()
	var max_health := GameState.fortress_max_health
	var health := GameState.fortress_health
	_form.tier = 2
	_form.wave_finished.emit(_form.open_wave())
	await get_tree().process_frame
	assert_int(GameState.fortress_max_health).is_equal(max_health + FortressTier.health_bonus(2))
	assert_int(GameState.fortress_health).is_equal(health + FortressTier.health_bonus(2))
	assert_array(_form.shown).is_equal([[0, 0], [2, FortressTier.health_bonus(2)]])


func test_a_fallen_fortress_does_not_grow() -> void:
	_build()
	var max_health := GameState.fortress_max_health
	_form.tier = 2
	_form.fortress_fell.emit(_form.open_wave())
	await get_tree().process_frame
	assert_int(GameState.fortress_max_health).is_equal(max_health)
	assert_array(_form.shown).is_equal([[0, 0]])


## Rasten und Fortsetzen melden sich für die Sitzung und die Spur, in der Reihenfolge des
## Wellenkampfs: `run_resumed` nach `run_started`, `run_suspended` vor `run_ended`.
func test_rest_and_resume_signal_like_the_wave_fight() -> void:
	var level := _map_level()
	RunSave.store(RunSave.build(level, 3, 1, {"fortress_health": 90}, 1000, 2000), PROFILE)
	var state := _saved()
	state["added"] = ["t2"]
	RunRequest.start_level(level, state)
	_listen()
	_build(true)
	_fight._ask_leave()
	(_confirm().get_node("%ActionButton") as Button).pressed.emit()
	assert_array(_seen).contains_exactly(["run_started", "run_resumed", "wave_started",
			"run_suspended", "run_ended"])
	assert_array(_args["run_resumed"]).is_equal([3, 1000])
	assert_array(_args["run_suspended"]).is_equal([3, 5])
	assert_int(int(_saved()["run_started_at"])).is_equal(1000)
	SaveCoordinator.discard_uncommitted()
	SessionLog.reload()
