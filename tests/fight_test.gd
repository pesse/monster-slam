extends GdUnitTestSuite
## Das Gerüst (scenes/battle/fight.tscn, ADR 0040) mit einer Form zum Testen: Plätze, Pause,
## Verlassen mit Rückfrage, Abschluss über WaveStats und die Lauf- und Wellensignale.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"


## Eine Form ohne Bühne: was sie meldet, bestimmt der Test.
class TestForm extends FightForm:
	var input_on := false
	var started: Array[int] = []
	var open := {"correct": 0, "missed": 0, "score": 0, "xp": 0, "damaged": false, "played": []}
	var header := Label.new()
	var bar := Button.new()
	var choice := Label.new()

	func describe() -> Dictionary:
		return FightKinds.RAMPART

	func fortress_tier() -> int:
		return 0

	func start_run(_bonuses: Dictionary) -> bool:
		return true

	func warm_up() -> void:
		pass

	func zoom(_factor: float) -> void:
		pass

	func start_wave(number: int, _carry: Dictionary) -> void:
		started.append(number)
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


func _build(book := false) -> void:
	_form = TestForm.new()
	_fight = load(FIGHT_SCENE).instantiate()
	_fight.form = _form
	_fight.auto_start = false
	_fight.book_results = book
	add_child(_fight)
	_fight.begin()


func _stats() -> PanelContainer:
	return _fight.get_node("%WaveStats")


func _listen() -> void:
	for id in ["run_started", "wave_started", "wave_cleared", "run_ended"]:
		var tap := func(a = null, b = null) -> void:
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
	assert_bool(_fight._leaving).is_true()


func test_leaving_a_booked_wave_asks_first() -> void:
	_build()
	_form.open["missed"] = 1
	_fight._ask_leave()
	var confirm: ConfirmDialog = _fight.get_node("%LeaveConfirm")
	assert_bool(confirm.visible).is_true()
	assert_bool(_form.input_on).is_false()
	assert_bool(_fight._leaving).is_false()
	(confirm.get_node("%CancelButton") as Button).pressed.emit()
	assert_bool(_form.input_on).is_true()
	_fight._ask_leave()
	(confirm.get_node("%ActionButton") as Button).pressed.emit()
	assert_bool(_fight._leaving).is_true()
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


## Nach der letzten Welle gibt es keine nächste: nur der Weg zurück.
func test_the_last_wave_offers_no_next_one() -> void:
	_build()
	var result := _form.open_wave()
	result["last"] = true
	_form.wave_finished.emit(result)
	await get_tree().process_frame
	(_stats().get_node("%ResultContinue") as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(_fight.over()).is_true()
	assert_bool((_stats().get_node("%StartButton") as Control).visible).is_false()
	assert_bool((_stats().get_node("%NextChoice") as Control).visible).is_false()
	assert_str((_stats().get_node("%DefeatLabel") as Label).text).is_equal(_stats().DONE_TEXT)
	_stats().next_wave_requested.emit()
	assert_array(_form.started).contains_exactly([1])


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
