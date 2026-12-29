extends GdUnitTestSuite
## Der Wehrgang als Form im Gerüst (scenes/battle/rampart_form.tscn in fight.tscn, ADR 0035,
## ADR 0040) — mit erfundenen Begriffen, ohne Buchung in Lernstand, Erfahrung und Wallet.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
const SCENE := "res://scenes/battle/rampart_form.tscn"

## Der Platz, der in jeder Welle besetzt ist.
const MIDDLE := 3
## Eine Welle, in der jeder Platz besetzt ist und ein Bolzen 30 HP kostet.
const FULL_WAVE := 6
## Der Rastplatz der Tests (RunSave).
const PROFILE := "zz-rampart-rest"

var _fight: Fight
var _form: RampartForm
## Die gelernten Fähigkeiten des Entwicklungsprofils; jeder Test beginnt ohne.
var _learned: PackedStringArray
## Namen der gesendeten Signale eines `_booked_run`.
var _seen: Array = []
## Argumente der Lauf- und Wellensignale eines `_booked_run`: Name -> [Argumente].
var _args: Dictionary = {}


func before_test() -> void:
	_learned = SkillBook.unlocked
	SkillBook.unlocked = PackedStringArray()


func after_test() -> void:
	SkillBook.unlocked = _learned
	GameState.reset()
	DirAccess.remove_absolute(RunSave.path(PROFILE))
	RunRequest.start_expert()


func _terms(count := 6) -> Array:
	var out: Array = []
	for id in "abcdefghijklmnopqrstuvwxyz".left(count):
		out.append({"id": "term.zz.%s" % id, "term": "Begriff %s" % id,
				"definition": "Beschreibung %s" % id, "topic": "topic.zz.t"})
	return out


## Gerüst und Form, gebucht wird nichts; der Lauf beginnt mit `_begin`.
func _make(book := false) -> void:
	_form = load(SCENE).instantiate()
	_form.book_results = book
	_fight = auto_free(load(FIGHT_SCENE).instantiate())
	_fight.form = _form
	_fight.auto_start = false
	_fight.book_results = book
	add_child(_fight)


func _begin(terms: Array, tier := -1, topics: Array = []) -> void:
	_form.use_terms(terms, tier, topics)
	_fight.begin()


func _build(tier := 0) -> void:
	_make()
	_begin(_terms(), tier)
	_form._select(MIDDLE)


## Wie `_build`, aber mit einem Monster auf jedem Platz.
func _build_full(tier := 0) -> void:
	_make()
	_begin(_terms(20), tier)
	_fight._start_wave(FULL_WAVE)


func _mouse(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	_form._on_field_input(event)


func _drag(from: Vector2, by: Vector2) -> void:
	_mouse(from, true)
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = from + by
	event.relative = by
	_form._on_field_input(event)
	_mouse(from + by, false)


## Ein Punkt auf dem Monster: zwischen Kopf und Füßen.
func _body_of(slot: int) -> Vector2:
	var stage: RampartStage = _form._stage
	var at: Vector2 = RampartStage.SLOTS[slot]
	var camera: Camera3D = stage.get_node("%Camera")
	return (stage.head_point(slot) + camera.unproject_position(Vector3(at.x, 0.0, at.y))) * 0.5


func _wait_for_turn() -> void:
	await get_tree().create_timer(RampartStage.TURN_TIME + 0.1).timeout


## Die erste falsche, noch nicht gesperrte Karte des gewählten Monsters.
func _wrong_index() -> int:
	var answer := int(_form.selected_question()["answer"])
	for i in 4:
		if i != answer and not _form.is_locked(i):
			return i
	return -1


func test_a_wave_puts_five_monsters_up() -> void:
	_build()
	assert_int(_form.standing()).is_equal(5)
	assert_int((_form.selected_question()["options"] as Array).size()).is_equal(4)


## Eine neue Welle wählt kein Monster vor; erst ein Klick oder eine Pfeiltaste zeigt eine Frage.
func test_a_new_wave_selects_no_monster() -> void:
	_make()
	_begin(_terms(), 0)
	assert_int(_form._selected).is_equal(-1)
	assert_dict(_form.selected_question()).is_empty()
	assert_int(_form._next_slot(_form._selected, 1)).is_equal(1)
	assert_int(_form._next_slot(_form._selected, -1)).is_equal(5)


func test_a_wrong_card_hurts_the_wall_and_the_monster_stays() -> void:
	_build()
	var wrong := _wrong_index()
	await _form.choose(wrong)
	assert_int(GameState.fortress_health).is_equal(
			GameState.fortress_max_health - _form.MISS_DAMAGE)
	assert_int(_form.standing()).is_equal(5)
	assert_array(_form.booked).has_size(1)
	assert_bool(_form.booked[0]["correct"]).is_false()


## Nur der erste Versuch je Monster zählt; ein späterer Treffer bucht nichts mehr.
func test_only_the_first_try_is_booked() -> void:
	_build()
	var q: Dictionary = _form.selected_question()
	var wrong := _wrong_index()
	await _form.choose(wrong)
	assert_str(_form.selected_question()["learnable_id"]).is_equal(q["learnable_id"])
	assert_bool(_form.is_locked(wrong)).is_true()
	await _form.choose(wrong)
	assert_array(_form.booked).has_size(1)
	await _form.choose(int(q["answer"]))
	assert_array(_form.booked).has_size(1)
	assert_int(_form.standing()).is_equal(4)


func test_a_right_card_fells_the_monster() -> void:
	_build()
	var q: Dictionary = _form.selected_question()
	await _form.choose(int(q["answer"]))
	assert_int(_form.standing()).is_equal(4)
	assert_int(_form._selected).is_equal(-1)
	assert_int(GameState.fortress_health).is_equal(GameState.fortress_max_health)
	assert_int(GameState.monsters_defeated).is_equal(1)
	assert_bool(_form.booked[0]["correct"]).is_true()


func test_the_wall_falls() -> void:
	_build()
	GameState.fortress_health = _form.MISS_DAMAGE
	await _form.choose(_wrong_index())
	assert_bool(_form.over()).is_true()
	assert_int(GameState.fortress_health).is_equal(0)


func test_no_terms_no_monsters() -> void:
	_make()
	_begin([])
	assert_int(_form.standing()).is_equal(0)


## Jede Festungsstufe trägt den Spieler: die Kamera steht über der Festung, jedes Monster ist
## frei zu sehen (kein Teil der Festung zwischen Auge und Monster). Gewählt steht es
## waagerecht in der Bildmitte, der Kopf über der Frageblase.
func test_every_fortress_tier_gives_a_clear_view() -> void:
	for tier in FortressTier.MAX_TIER + 1:
		_build_full(tier)
		var stage: RampartStage = _form._stage
		var camera: Camera3D = stage.get_node("%Camera")
		var fortress: Node3D = stage.get_node("%Fortress")
		var eye := camera.global_position
		assert_float(eye.y).override_failure_message("Stufe %d: Kamera nicht über der Festung" % tier)\
				.is_greater(RampartStage.top_at(fortress, eye.x, eye.z, RampartStage.STAND_RADIUS))
		var screen := get_viewport().get_visible_rect()
		for slot in RampartStage.SLOTS.size():
			var at: Vector2 = RampartStage.SLOTS[slot]
			var body := Vector3(at.x, 1.0, at.y)
			for mi: MeshInstance3D in fortress.find_children("*", "MeshInstance3D", true, false):
				var box := mi.global_transform * mi.mesh.get_aabb()
				assert_bool(box.intersects_segment(eye, body) != null)\
						.override_failure_message("Stufe %d: %s verdeckt Platz %d" % [tier, mi.name, slot])\
						.is_false()
			_form._select(slot)
			await _wait_for_turn()
			var head := stage.head_point(slot)
			assert_float(head.x).override_failure_message("Stufe %d: Kopf %d bei %s" % [tier, slot, head])\
					.is_equal_approx(screen.get_center().x, 2.0)
			assert_float(head.y).override_failure_message("Stufe %d: Kopf %d bei %s" % [tier, slot, head])\
					.is_between(0.0, screen.size.y * 0.4)
		_fight.free()


## Wie im Kampf: jede Stufe gibt der Mauer 25 HP mehr (FortressTier.health_bonus).
func test_the_wall_grows_with_the_tier() -> void:
	_build(0)
	var base: int = GameState.fortress_max_health
	_fight.free()
	_build(FortressTier.MAX_TIER)
	assert_int(GameState.fortress_max_health).is_equal(base + FortressTier.health_bonus(FortressTier.MAX_TIER))


## Ein Klick auf ein Monster wählt es, auch in der hinteren Reihe.
func test_a_click_on_a_monster_selects_it() -> void:
	_build_full()
	var stage: RampartStage = _form._stage
	for slot in RampartStage.SLOTS.size():
		var body := _body_of(slot)
		assert_int(stage.slot_at(body)).is_equal(slot)
		_mouse(body, true)
		_mouse(body, false)
		assert_int(_form._selected).is_equal(slot)
	assert_int(stage.slot_at(Vector2(2, 2))).is_equal(-1)


## Der Bolzen eines Monsters startet vorn an seiner Armbrust, nicht an der Hand.
func test_the_bolt_leaves_from_the_crossbow_muzzle() -> void:
	_build_full()
	var stage: RampartStage = _form._stage
	for slot in RampartStage.SLOTS.size():
		var crossbow: Node3D = stage._on_slot[slot]["crossbow"]
		var mesh := crossbow.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var hull := (mesh.global_transform * mesh.mesh.get_aabb()).grow(0.1)
		var at := stage.muzzle(slot)
		assert_bool(hull.has_point(at)).override_failure_message("Platz %d" % slot).is_true()
		var hand := crossbow.get_parent_node_3d().global_position
		assert_float(at.distance_to(hand)).is_greater(hull.get_longest_axis_size() * 0.5)


## Der Umriss liegt auf dem Monster: neben ihm, auf Hüfthöhe, trifft ein Klick nichts.
func test_a_click_beside_a_monster_misses() -> void:
	_build_full()
	var stage: RampartStage = _form._stage
	var camera: Camera3D = stage.get_node("%Camera")
	for slot in RampartStage.SLOTS.size():
		var anim: AnimationPlayer = stage._on_slot[slot]["anim"]
		anim.play(RampartStage.IDLE, 0.0)
		anim.seek(0.5, true)
		var at: Vector2 = RampartStage.SLOTS[slot]
		assert_int(stage.slot_at(camera.unproject_position(Vector3(at.x, 1.0, at.y)))).is_equal(slot)
		for side: float in [-1.0, 1.0]:
			var beside := camera.unproject_position(Vector3(at.x, 1.0, at.y) + camera.global_basis.x * side * 1.6)
			assert_int(stage.slot_at(beside))\
					.override_failure_message("Platz %d, Seite %d" % [slot, side]).is_equal(-1)


## Nach je zwei Wellen steht ein Monster mehr da, bis jeder Platz besetzt ist.
func test_every_second_wave_adds_a_monster() -> void:
	_build()
	var sizes: Array = range(1, 10).map(func(n): return _form.wave_size(n))
	assert_array(sizes).contains_exactly([5, 5, 6, 6, 7, 7, 7, 7, 7])
	_fight.free()
	_build_full()
	assert_int(_form.standing()).is_equal(7)
	assert_int(GameState.wave_total).is_equal(7)


## Alle Plätze liegen vor der Mauerfront, und keine zwei Monster stehen ineinander.
func test_every_place_is_in_front_of_the_fortress() -> void:
	var slots := RampartStage.SLOTS
	for i in slots.size():
		assert_float(slots[i].y).is_less(RampartStage.FORT_FRONT_Z - 10.0)
		for j in i:
			assert_float(slots[i].distance_to(slots[j])).is_greater(4.0)
	assert_array(RampartStage.slots_for(5)).contains_exactly([1, 2, 3, 4, 5])
	assert_array(RampartStage.slots_for(7)).contains_exactly([0, 1, 2, 3, 4, 5, 6])


## Das Bild folgt der gezogenen Maus; gewählt wird dabei nichts, auch nicht auf einem Monster.
func test_dragging_turns_the_camera_and_selects_nothing() -> void:
	_build_full()
	var camera: Camera3D = _form._stage.get_node("%Camera")
	await _wait_for_turn()
	var from := _body_of(MIDDLE)
	_drag(from, Vector2(120, 0))
	assert_int(_form._selected).is_equal(-1)
	assert_float(_body_of(MIDDLE).x - from.x).is_between(90.0, 150.0)
	_drag(from, Vector2(100000, 100000))
	var home: Vector2 = _form._stage._look_home
	assert_float(camera.rotation.y).is_equal_approx(home.y + RampartStage.PAN_YAW, 0.001)
	assert_float(camera.rotation.x).is_equal_approx(home.x + RampartStage.PAN_PITCH, 0.001)


## Der Knopf steht nur da, solange keins gewählt ist, und geht vom zuletzt gewählten weiter.
func test_the_next_monster_button() -> void:
	_build_full()
	var button: Button = _form.get_node("%NextMonster")
	assert_bool(button.visible).is_true()
	button.pressed.emit()
	assert_int(_form._selected).is_equal(0)
	assert_bool(button.visible).is_false()
	_form._select(MIDDLE)
	_form.choose(int(_form.selected_question()["answer"]))
	assert_bool(button.visible).is_false()
	await _form._stage.impact
	await get_tree().process_frame
	assert_bool(button.visible).is_true()
	button.pressed.emit()
	assert_int(_form._selected).is_equal(MIDDLE + 1)


## Ein Thema fragt nur seine Begriffe; falsche Karten dürfen aus der ganzen Unit kommen.
func test_a_topic_asks_only_its_terms() -> void:
	_make()
	var terms := _terms()
	terms[4]["topic"] = "topic.zz.u"
	terms[5]["topic"] = "topic.zz.u"
	_begin(terms, 0, ["topic.zz.u"])
	assert_int(_form._pool.size()).is_equal(4)
	for q: Dictionary in _form._pool:
		assert_str(str(q["term"]["topic"])).is_equal("topic.zz.u")


func _xp_popups() -> Array:
	return _form._stage.get_children().filter(func(n: Node) -> bool: return n is XpPopup)


func test_a_first_try_hit_shows_its_xp_at_the_monster() -> void:
	_build()
	await _form.choose(int(_form.selected_question()["answer"]))
	var popups := _xp_popups()
	assert_array(popups).has_size(1)
	assert_int(_form._wave_xp).is_between(Experience.MONSTER_XP_MIN, Experience.MONSTER_XP_MAX)
	assert_str((popups[0] as XpPopup).text).is_equal("+%d XP" % _form._wave_xp)


func test_a_hit_after_a_miss_shows_no_xp() -> void:
	_build()
	var answer := int(_form.selected_question()["answer"])
	await _form.choose(_wrong_index())
	await _form.choose(answer)
	assert_array(_xp_popups()).is_empty()
	assert_int(_form._wave_xp).is_equal(0)


func _stats() -> PanelContainer:
	return _fight.get_node("%WaveStats")


## Wartet, bis die Auflösung weitergehen lässt, und geht weiter zum Abschluss.
func _finish_reveal() -> void:
	var go_on := _reveal().get_node("%ContinueBtn") as Button
	for i in 600:
		if not go_on.disabled:
			break
		await get_tree().process_frame
	go_on.pressed.emit()
	await get_tree().process_frame


## Der Abschluss (WaveStats) nennt die XP der Welle, einen Aufstieg nur, wenn es einen gab.
## Das Level am Anfang der Welle wird gesetzt, gebucht wird nichts.
func test_the_wave_end_names_xp_and_level() -> void:
	_build()
	_form._wave_xp = 37
	_form._end_wave()
	await get_tree().process_frame
	assert_bool(_stats().visible).is_true()
	assert_array(_stats().line_texts()).contains(["Erfahrung: +37 XP"])
	assert_bool(_stats().line_texts().any(func(t: String) -> bool: return t.contains("erreicht"))) \
			.is_false()
	_fight._start_wave(2)
	_fight._level_at_start = PlayerLevel.level - 1
	_form._end_wave()
	await get_tree().process_frame
	assert_array(_stats().line_texts()).contains(["Level %d erreicht: " % PlayerLevel.level])


func test_a_fallen_wall_still_names_the_xp_of_the_wave() -> void:
	_build()
	await _form.choose(int(_form.selected_question()["answer"]))
	var earned: int = _form._wave_xp
	_form._select(_form._next_slot(-1, 1))
	GameState.fortress_health = _form.MISS_DAMAGE
	_form.choose(_wrong_index())
	await _form.fortress_fell
	assert_bool(_form.over()).is_true()
	assert_bool(_fight.over()).is_true()
	await _finish_reveal()
	assert_array(_stats().line_texts()).contains(["Erfahrung: +%d XP" % earned])


## Der Wehrgang zählt „falsch beim ersten Versuch“, nicht „durchgelassen“.
func test_the_wave_end_names_first_try_misses() -> void:
	_build()
	await _form.choose(_wrong_index())
	_form._end_wave()
	await _finish_reveal()
	assert_array(_stats().line_texts()).contains(["Falsch beim ersten Versuch: 1"])
	assert_bool(_stats().line_texts().any(func(t: String) -> bool: return t.begins_with("Schwierigkeit"))) \
			.is_false()


## Der höchste Abschluss (Aufstieg und Kiste) passt ins kleinste Fenster.
func test_the_tallest_wave_end_fits_the_smallest_window() -> void:
	_build()
	_fight._level_at_start = PlayerLevel.level - 1
	_form._wave_score = 500
	_form._wave_correct = 5
	_form._end_wave()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool((_stats().get_node("%ChestRow") as Control).visible).is_true()
	assert_float(_stats().size.y).is_less_equal(648.0)
	assert_float(_stats().size.x).is_less_equal(1152.0)


func test_a_felled_monster_sounds_like_in_battle() -> void:
	_build()
	Sfx.last_played = &""
	await _form.choose(int(_form.selected_question()["answer"]))
	assert_str(String(Sfx.last_played)).is_equal("monster_kill")


func test_a_falling_skeleton_rattles() -> void:
	_build()
	Sfx.last_played = &""
	await _form._stage.shoot(1)
	assert_str(String(Sfx.last_played)).is_equal("skeleton_fall")


func test_the_crossbow_sounds_on_release() -> void:
	_build()
	Sfx.last_played = &""
	await _form._stage.fire_back(1)
	assert_str(String(Sfx.last_played)).is_equal("crossbow_shot")


## Erst die falsche Karte, beim Einschlag des Bolzens dann die Mauer.
func test_a_wrong_card_sounds_before_the_bolt_hits() -> void:
	_build()
	Sfx.last_played = &""
	_form.choose(_wrong_index())
	assert_str(String(Sfx.last_played)).is_equal("wrong_answer")
	await _form._stage.impact
	await get_tree().process_frame
	assert_str(String(Sfx.last_played)).is_equal("fortress_hit")


func test_the_end_of_a_wave_and_of_the_wall_sound() -> void:
	_build()
	_form._end_wave()
	assert_str(String(Sfx.last_played)).is_equal("wave_cleared")
	_fight._start_wave(2)
	_form._lose()
	assert_str(String(Sfx.last_played)).is_equal("fortress_destroyed")


## Die Uhr misst je Welle, vom Aufstellen bis zum Abschluss oder zur Niederlage.
func test_the_clock_runs_from_wave_start_to_wave_end() -> void:
	_build()
	var clock: BattleClock = _fight._battle_clock
	assert_str(clock.kind).is_equal("rampart")
	assert_bool(clock.emit_events).is_false()
	assert_bool(clock.is_running()).is_true()
	_form._end_wave()
	assert_bool(clock.is_running()).is_false()
	_fight._start_wave(2)
	assert_bool(clock.is_running()).is_true()
	_form._lose()
	assert_bool(clock.is_running()).is_false()


func test_the_clock_waits_while_the_leave_question_is_open() -> void:
	_build()
	await _form.choose(_wrong_index())
	var clock: BattleClock = _fight._battle_clock
	_fight._ask_leave()
	var held := clock.elapsed_ms()
	OS.delay_msec(50)
	assert_int(clock.elapsed_ms()).is_equal(held)
	assert_bool(clock.is_running()).is_true()
	(_fight.get_node("%LeaveConfirm") as ConfirmDialog).cancelled.emit()
	OS.delay_msec(50)
	assert_int(clock.elapsed_ms()).is_greater_equal(held + 50)


func test_an_empty_rampart_measures_nothing() -> void:
	_make()
	_begin([])
	assert_bool((_fight._battle_clock as BattleClock).is_running()).is_false()


# --- Auflösung nach der Welle -----------------------------------------------------

func _reveal() -> Control:
	return _fight.get_node("%LeakReveal")


func _card() -> RevealCard:
	var cards := (_reveal().get_node("%Stage") as Control).get_children().filter(
			func(c: Node) -> bool: return not c.is_queued_for_deletion())
	return cards.back() as RevealCard


func _text(label: String) -> String:
	return (_card().get_node("%" + label) as Label).text


## Beantwortet alle Monster im ersten Versuch richtig, das letzte ohne zu warten.
func _clear_wave() -> void:
	while _form.standing() > 0:
		_form._select(_form._next_slot(-1, 1))
		var answer := int(_form.selected_question()["answer"])
		if _form.standing() == 1:
			_form.choose(answer)
			await get_tree().create_timer(_form.LAST_XP_TIME + 3.0).timeout
		else:
			await _form.choose(answer)


func test_a_flawless_wave_shows_every_card_before_the_chest() -> void:
	_build()
	await _clear_wave()
	assert_bool(_reveal().visible).is_true()
	assert_bool(_stats().visible).is_false()
	assert_str((_reveal().get_node("%Progress") as Label).text).is_equal("Karte 1 / 5")
	assert_bool((_reveal().get_node("%NextBtn") as Button).disabled).is_false()
	assert_bool((_reveal().get_node("%FlagBtn") as Button).visible).is_false()
	(_reveal().get_node("%ContinueBtn") as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(_reveal().visible).is_false()
	assert_bool(_stats().visible).is_true()


## Die Karte zeigt die gestellte Frage und die richtige Antwort, nicht die gewählte.
func test_the_card_shows_the_asked_question_and_the_right_answer() -> void:
	_build()
	var q: Dictionary = _form.selected_question()
	GameState.fortress_health = _form.MISS_DAMAGE
	await _form.choose(_wrong_index())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_str(_text("Type")).is_equal(str(_form.ASK[q["direction"]]))
	assert_str(_text("Prompt")).is_equal(str(q["prompt"]))
	assert_str(_text("Primary")).is_equal(str(q["options"][q["answer"]]))
	assert_bool((_card().get_node("%Source") as Label).visible).is_false()


## Fällt die Mauer, kommt nur, was einen Versuch hatte; der Rest bleibt verborgen.
func test_a_fallen_wall_reveals_only_tried_questions() -> void:
	_build()
	await _form.choose(int(_form.selected_question()["answer"]))
	_form._select(_form._next_slot(-1, 1))
	GameState.fortress_health = _form.MISS_DAMAGE
	await _form.choose(_wrong_index())
	assert_bool(_reveal().visible).is_true()
	assert_bool(_stats().visible).is_false()
	assert_array(_form._played).has_size(2)
	assert_array(_form._played.map(func(i): return i["leaked"])).contains_exactly([false, true])


## Ein zweiter Versuch macht aus einer falschen Frage keine richtige.
func test_a_miss_stays_a_miss_in_the_reveal() -> void:
	_build()
	var answer := int(_form.selected_question()["answer"])
	await _form.choose(_wrong_index())
	await _form.choose(answer)
	assert_array(_form._played).has_size(1)
	assert_bool(_form._played[0]["leaked"]).is_true()


func test_a_new_wave_starts_with_no_cards() -> void:
	_build()
	await _form.choose(int(_form.selected_question()["answer"]))
	_fight._start_wave(2)
	assert_array(_form._played).is_empty()


## Während der Frage steht das Lernziel nirgends, auf der Karte danach schon.
func test_the_objective_shows_only_with_the_solution() -> void:
	_make()
	var terms := _terms()
	for term: Dictionary in terms:
		term["objective_entry"] = {"id": "zz4:FL-9.9.9", "level": "K3", "title": "Beispielabschnitt"}
		term["source"] = {"title": "Musterlehrplan", "version": "1.0"}
	_begin(terms, 0)
	_form._select(MIDDLE)
	for label: Label in _form.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			assert_str(label.text).not_contains("FL-9.9.9")
	GameState.fortress_health = _form.MISS_DAMAGE
	await _form.choose(_wrong_index())
	await get_tree().process_frame
	await get_tree().process_frame
	var source := _card().get_node("%Source") as Label
	assert_str(source.text).is_equal(
			"Lernziel FL-9.9.9 (K3) · Beispielabschnitt · Musterlehrplan 1.0")
	assert_bool(_card().solution().is_ancestor_of(source)).is_true()
	assert_float(_card().solution().modulate.a).is_equal(0.0)


## Die Pfeiltasten wählen während der Auflösung kein Monster.
func test_keys_do_not_reach_the_field_during_the_reveal() -> void:
	_build()
	GameState.fortress_health = _form.MISS_DAMAGE
	await _form.choose(_wrong_index())
	var before: int = _form._selected
	_form._over = false
	_form._step(1)
	assert_int(_form._selected).is_equal(before)


# --- Fähigkeiten und Schaden je Welle (Issue #92) ----------------------------------

func _build_with(skills: Array) -> void:
	SkillBook.unlocked = PackedStringArray(skills)
	_build()


func test_the_damage_grows_with_the_wave() -> void:
	_build()
	var damages: Array = range(1, 10).map(func(n): return _form.miss_damage(n))
	assert_array(damages).contains_exactly([10, 14, 18, 22, 26, 30, 34, 38, 42])
	_fight.free()
	_build_full()
	_form._select(MIDDLE)
	await _form.choose(_wrong_index())
	assert_int(GameState.fortress_health).is_equal(GameState.fortress_max_health - 30)


func test_armor_takes_the_bolt_first() -> void:
	_build_with(["skill.armor.root"])
	assert_int(GameState.fortress_armor).is_equal(10)
	GameState.fortress_armor = 4
	await _form.choose(_wrong_index())
	assert_int(GameState.fortress_armor).is_equal(0)
	assert_int(GameState.fortress_health).is_equal(GameState.fortress_max_health - 6)
	# Durchgelassen ist im Wehrgang keiner.
	assert_int(GameState.monsters_leaked).is_equal(0)


func test_every_wave_repairs_the_armor() -> void:
	_build_with(["skill.armor.root", "skill.armor.gate"])
	GameState.fortress_armor = 0
	_fight._start_wave(2)
	assert_int(GameState.fortress_armor).is_equal(GameState.fortress_armor_regen)
	assert_int(GameState.fortress_armor).is_greater(0)


## Geheilt wird im ersten Versuch, auch ohne Fähigkeit um den Grundwert.
func test_only_a_first_try_hit_heals() -> void:
	_build()
	GameState.fortress_health = 50
	await _form.choose(int(_form.selected_question()["answer"]))
	assert_int(GameState.fortress_health).is_equal(50 + GameState.FORTRESS_BASE_HEAL_PER_CORRECT)
	_form._select(_form._next_slot(-1, 1))
	var answer := int(_form.selected_question()["answer"])
	await _form.choose(_wrong_index())
	var after_miss := GameState.fortress_health
	await _form.choose(answer)
	assert_int(GameState.fortress_health).is_equal(after_miss)


func test_the_healing_skill_heals_more() -> void:
	_build_with(["skill.heal.root"])
	GameState.fortress_health = 50
	await _form.choose(int(_form.selected_question()["answer"]))
	assert_int(GameState.fortress_health).is_equal(50 + GameState.FORTRESS_BASE_HEAL_PER_CORRECT + 1)


func _blasts() -> Array:
	return _form._stage.get_children().filter(func(n: Node) -> bool: return n is Blast)


## Nur das getroffene Monster fällt; die Nachbarn zucken.
func test_the_explosive_arrow_fells_only_its_target() -> void:
	_build_with(["skill.scout.blast"])
	assert_bool(_form._stage.explosive).is_true()
	await get_tree().create_timer(2.5).timeout
	await _form.choose(int(_form.selected_question()["answer"]))
	assert_array(_blasts()).has_size(1)
	assert_int(_form.standing()).is_equal(4)
	for slot: int in [2, 4]:
		var anim: AnimationPlayer = _form._stage._on_slot[slot]["anim"]
		assert_str(str(anim.current_animation)).is_equal(str(RampartStage.HIT))
	assert_bool(_form._stage.has_monster(1)).is_true()


func test_without_the_skill_nothing_explodes() -> void:
	_build()
	await _form.choose(int(_form.selected_question()["answer"]))
	assert_array(_blasts()).is_empty()


## Der Umkreis erreicht zu jedem Platz den nächsten auf jeder Seite.
func test_the_blast_reaches_the_direct_neighbours() -> void:
	for i in RampartStage.SLOTS.size() - 1:
		assert_float(RampartStage.SLOTS[i].distance_to(RampartStage.SLOTS[i + 1])) \
				.is_less_equal(RampartStage.BLAST_FLINCH_RADIUS)


# --- Sitzung und Signale (Issue #93) -----------------------------------------------

## Spielt `play` auf einem Wehrgang, der bucht. Unter gdUnit4 kommt davon nichts auf die
## Platte; danach gilt in den Speichern wieder der Stand der Dateien.
func _booked_run(play: Callable) -> Dictionary:
	_seen.clear()
	_args.clear()
	var signals := ["rampart_answered", "run_started", "run_ended", "wave_started",
			"wave_cleared", "monster_defeated", "fortress_damaged", "item_reviewed",
			"task_mastered", "task_regained", "term_mastered"]
	var taps := {}
	for entry in EventBus.get_signal_list():
		var id := str(entry["name"])
		if id in signals:
			var tap := (func(a = null, b = null, _c = null, _d = null) -> void:
				_seen.append(id)
				_args[id] = [a, b])
			taps[id] = tap
			EventBus.connect(id, tap)
	var before := SessionLog.sessions().size()
	_make(true)
	_begin(_terms(), 0)
	_form._select(MIDDLE)
	await play.call()
	_fight.free()
	for id: String in taps:
		EventBus.disconnect(id, taps[id])
	var added := SessionLog.sessions().slice(before)
	SaveCoordinator.discard_uncommitted()
	SessionLog.reload()
	return added[0] if not added.is_empty() else {}


func test_an_aborted_run_is_a_session_and_counts_first_tries_only() -> void:
	var session := await _booked_run(func() -> void:
		var answer := int(_form.selected_question()["answer"])
		await _form.choose(_wrong_index())
		await _form.choose(answer)
		_form._select(_form._next_slot(-1, 1))
		await _form.choose(int(_form.selected_question()["answer"])))
	assert_str(SessionLog.kind_of(session)).is_equal(SessionLog.KIND_RAMPART)
	assert_int(int(session["answers"])).is_equal(2)
	assert_int(int(session["correct"])).is_equal(1)
	assert_int(int(session["waves_cleared"])).is_equal(0)
	assert_int(int(session["ended_at"])).is_greater(0)
	assert_array(_seen).contains_exactly(
			["run_started", "wave_started", "item_reviewed", "rampart_answered",
			"item_reviewed", "rampart_answered", "run_ended"])
	assert_dict(_args["run_started"][0]).is_equal(FightKinds.RAMPART)


## Bringt die Aufgabe `id` knapp unter die Schwelle: die nächste richtige Antwort meistert sie.
func _almost(id: String) -> void:
	PlayerProgress.record(id, true)
	PlayerProgress._records[id]["confidence"] = PlayerProgress.MASTERY_CONFIDENCE - 0.001


## Trägt den Begriff der gewählten Frage ein; die übrigen Aufgaben des Begriffs sitzen schon.
func _last_task_of_a_term() -> String:
	var id := str(_form.selected_question()["learnable_id"])
	var term_id := id.get_slice(":", 2)
	var term: Dictionary = _terms().filter(func(t): return t["id"] == term_id)[0]
	ContentRegistry.terms["topic.zz.t"] = {"id": "topic.zz.t", "book": "zz", "unit": 1,
			"terms": _terms()}
	ContentRegistry._term_index_generation = -1
	for direction: String in TermQuiz.directions_of(term):
		var other := TermQuiz.learnable_id(direction, term_id)
		_almost(other)
		if other != id:
			PlayerProgress.record(other, true)
	return term_id


## Wie im Wellenkampf: gefeiert wird nach dem Einschlag, der Baum steht, dann geht es weiter.
func test_a_mastered_term_is_celebrated_before_the_fight_goes_on() -> void:
	var seen := {"paused": false, "busy": false, "headline": "", "detail": "", "term": ""}
	await _booked_run(func() -> void:
		seen["term"] = _last_task_of_a_term()
		var celebration := _form.ledger.celebration
		celebration.started.connect(func(_ms: int) -> void:
			if str(seen["headline"]).is_empty():
				seen["paused"] = get_tree().paused
				seen["busy"] = _fight._is_busy()
				seen["headline"] = (celebration.get_node("%Headline") as Label).text
				seen["detail"] = (celebration.get_node("%Detail") as Label).text)
		await _form.choose(int(_form.selected_question()["answer"]))
		seen["after"] = get_tree().paused or _fight._is_busy())
	ContentRegistry.terms.erase("topic.zz.t")
	ContentRegistry._term_index_generation = -1
	assert_array(_seen).contains(["task_mastered", "term_mastered"])
	assert_str(str(_args["term_mastered"][0])).is_equal(str(seen["term"]))
	assert_str(str(seen["headline"])).is_equal("Begriff gemeistert!")
	assert_str(str(seen["detail"])).starts_with("Begriff ")
	assert_bool(seen["paused"]).is_true()
	assert_bool(seen["busy"]).is_true()
	assert_bool(seen["after"]).is_false()


## Sitzt der Begriff erst in einer Aufgabe, ist nur sie gemeistert.
func test_a_mastered_task_alone_is_no_mastered_term() -> void:
	await _booked_run(func() -> void:
		_almost(str(_form.selected_question()["learnable_id"]))
		await _form.choose(int(_form.selected_question()["answer"])))
	assert_array(_seen).contains(["task_mastered"])
	assert_array(_seen).not_contains(["term_mastered"])


## War die letzte offene Aufgabe schon einmal gemeistert, ist der Begriff trotzdem jetzt komplett.
func test_a_regained_task_completes_its_term() -> void:
	var seen := {"term": ""}
	await _booked_run(func() -> void:
		seen["term"] = _last_task_of_a_term()
		PlayerProgress._records[str(_form.selected_question()["learnable_id"])]["mastered_at"] = 1000
		await _form.choose(int(_form.selected_question()["answer"])))
	ContentRegistry.terms.erase("topic.zz.t")
	ContentRegistry._term_index_generation = -1
	assert_array(_seen).contains(["task_regained", "term_mastered"])
	assert_array(_seen).not_contains(["task_mastered"])
	assert_str(str(_args["term_mastered"][0])).is_equal(str(seen["term"]))


## Ein Treffer auf eine Aufgabe, die schon sitzt, meldet nichts.
func test_a_hit_on_a_mastered_task_is_no_mastery() -> void:
	await _booked_run(func() -> void:
		var id := str(_form.selected_question()["learnable_id"])
		_almost(id)
		PlayerProgress.record(id, true)
		await _form.choose(int(_form.selected_question()["answer"])))
	assert_array(_seen).not_contains(["task_mastered", "task_regained", "term_mastered"])


## Eine Aufgabe, die zuletzt daneben ging, bringt im ersten Versuch die Revanche.
func test_a_hit_brings_the_badges_of_the_wave_fight() -> void:
	var earned: Array = []
	var tap := func(id: String, _tier: int) -> void: earned.append(id)
	EventBus.badge_earned.connect(tap)
	await _booked_run(func() -> void:
		var id := str(_form.selected_question()["learnable_id"])
		PlayerProgress.record(id, false)
		PlayerProgress._records[id]["confidence"] = 0.5
		await _form.choose(int(_form.selected_question()["answer"])))
	EventBus.badge_earned.disconnect(tap)
	assert_array(earned).contains(["revenge"])


func test_a_run_without_an_answer_is_no_session() -> void:
	var session := await _booked_run(func() -> void: pass)
	assert_dict(session).is_empty()


func test_a_fallen_wall_ends_the_session_once() -> void:
	var session := await _booked_run(func() -> void:
		GameState.fortress_health = 1
		await _form.choose(_wrong_index()))
	assert_int(int(session["answers"])).is_equal(1)
	assert_bool(bool(session["last_wave_won"])).is_false()
	assert_array(_seen).contains_exactly(
			["run_started", "wave_started", "item_reviewed", "rampart_answered", "run_ended"])
	var summary: Dictionary = _args["run_ended"][0]
	assert_str(str(summary["kind"])).is_equal("rampart")
	assert_bool(bool(summary["last_wave_won"])).is_false()


func test_a_won_wave_counts_and_leaving_after_it_ends_the_session() -> void:
	var session := await _booked_run(func() -> void:
		await _form.choose(int(_form.selected_question()["answer"]))
		_form._end_wave())
	assert_int(int(session["waves_cleared"])).is_equal(1)
	assert_bool(bool(session["last_wave_won"])).is_true()
	assert_int(int(session["monsters_defeated"])).is_equal(0)


## Eine gewonnene Welle meldet sich wie im Wellenkampf, mit den Tatsachen und dem Merkmal
## der Form (ADR 0040).
func test_a_won_wave_sends_wave_cleared_as_a_choice() -> void:
	await _booked_run(func() -> void:
		await _form.choose(_wrong_index())
		await _form.choose(int(_form.selected_question()["answer"]))
		_form._end_wave())
	assert_array(_seen).contains(["wave_cleared"])
	var result: Dictionary = _args["wave_cleared"][1]
	assert_str(str(_args["wave_cleared"][0])).is_equal("rampart_1")
	assert_str(str(result["kind"])).is_equal("rampart")
	assert_str(str(result["answer_mode"])).is_equal(FightKinds.CHOICE)
	assert_bool(bool(result["damaged"])).is_true()
	assert_int(int(result["correct"])).is_equal(0)
	assert_int(int(result["missed"])).is_equal(1)
	assert_int(int(result["fortress_health"])).is_equal(GameState.fortress_health)


# --- Ein Lauf ohne Grenzen, Rasten (ADR 0040, Punkte 7 und 8) ------------------------

## Die Begriffe der stehenden Monster und der schon gespielten Fragen dieser Welle.
func _wave_terms() -> Array:
	var out: Array = []
	for slot: int in _form._slots:
		out.append(str(_form._slots[slot]["question"]["term_id"]))
	for card: Dictionary in _form.open_wave()["played"]:
		out.append(str(card["learnable_id"]).get_slice(":", 2))
	return out


func _rampart_level() -> Dictionary:
	var levels := MapLevel.levels_for("zz_book", 1, 2, [], [{"id": "topic.zz.t", "title": "T"}])
	return MapLevel.combine(levels, [MapLevel.RAMPART_KEY])


## Wie `_make`, mit dem Rastplatz der Tests.
func _make_resting() -> void:
	_make()
	_fight.profile = PROFILE


func test_the_run_goes_past_six_waves_and_past_an_asked_pool() -> void:
	_make()
	_begin(_terms(3), 0)
	for number in range(1, 10):
		_fight._start_wave(number)
		assert_int(_form.standing()).is_equal(3)
	_form._end_wave()
	await get_tree().process_frame
	assert_bool(_fight.over()).is_false()
	_stats_next()
	assert_int(_fight.wave).is_equal(10)
	assert_int(_form.standing()).is_equal(3)


func _stats_next() -> void:
	(_fight.get_node("%WaveStats") as PanelContainer).next_wave_requested.emit()


func test_no_wave_asks_two_questions_on_one_term() -> void:
	_make()
	_begin(_terms(8), 0)
	for number in range(1, 9):
		_fight._start_wave(number)
		var terms := _wave_terms()
		for term in terms:
			assert_int(terms.count(term)).override_failure_message("Welle %d: %s" % [number, terms]) \
					.is_equal(1)


## Was die Welle hinter sich hat, geht über den Stand (JSON) in die fortgesetzte Welle: nur
## die übrigen Monster, mit neuen Fragen zu Begriffen, die sie noch nicht hatte.
func test_the_open_wave_round_trips() -> void:
	_make()
	_begin(_terms(20), 0)
	_form._select(MIDDLE)
	await _form.choose(int(_form.selected_question()["answer"]))
	_form._select(_form._next_slot(-1, 1))
	await _form.choose(_wrong_index())
	var open := _form.open_wave()
	assert_int(int(open["remaining"])).is_equal(4)
	assert_int(int(open["total"])).is_equal(5)
	var played: Array = open["played"]
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_fight._saved_wave(open)))
	_fight._start_wave(1, saved)
	assert_int(_form.standing()).is_equal(4)
	assert_int(GameState.wave_total).is_equal(5)
	assert_int(GameState.wave_resolved).is_equal(1)
	var again := _form.open_wave()
	assert_int(int(again["correct"])).is_equal(1)
	assert_int(int(again["missed"])).is_equal(1)
	assert_bool(bool(again["damaged"])).is_true()
	assert_int(int(again["xp"])).is_equal(int(open["xp"]))
	assert_array(again["played"]).has_size(2)
	var terms := _wave_terms()
	for card: Dictionary in played:
		assert_int(terms.count(str(card["learnable_id"]).get_slice(":", 2))).is_equal(1)


## Esc in Welle 3 rastet mitten in der Welle; Fortsetzen bringt dieselbe Welle mit ihrem
## Ergebnis und den übrigen Monstern zurück und verbraucht den Stand.
func test_a_rest_in_the_wave_carries_its_result() -> void:
	RunRequest.start_level(_rampart_level())
	_make_resting()
	_begin(_terms(20), 0)
	_fight._start_wave(3)
	_form._select(MIDDLE)
	await _form.choose(int(_form.selected_question()["answer"]))
	_form._select(_form._next_slot(-1, 1))
	await _form.choose(_wrong_index())
	var health := GameState.fortress_health
	_fight._ask_leave()
	(_fight.get_node("%LeaveConfirm/%ActionButton") as Button).pressed.emit()
	var state := RunSave.of_unit("zz_book", 1, PROFILE, FightKinds.RAMPART["kind"])
	assert_int(int(state["next_wave"])).is_equal(3)
	assert_int(int(state["wave"]["remaining"])).is_equal(5)
	_fight.free()
	RunRequest.start_level(_rampart_level(), state)
	_make_resting()
	_begin(_terms(20), 0)
	assert_dict(RunSave.all(PROFILE)).is_empty()
	assert_int(_fight.wave).is_equal(3)
	assert_int(_form.standing()).is_equal(5)
	assert_int(GameState.fortress_health).is_equal(health)
	var open := _form.open_wave()
	assert_int(int(open["correct"])).is_equal(1)
	assert_int(int(open["missed"])).is_equal(1)
	assert_int(int(open["total"])).is_equal(6)
	assert_array(open["played"]).has_size(2)


## Ein Platz je Unit und Form: der Wehrgang rastet neben dem Wellenlauf derselben Unit, und
## sein Fortsetzen nimmt nur seinen Platz.
func test_a_rested_rampart_leaves_the_wave_run_of_its_unit() -> void:
	var waves := MapLevel.combine(MapLevel.levels_for("zz_book", 1, 2), ["t1"])
	RunSave.store(RunSave.build(waves, 9, 3, {}, 1, 2), PROFILE)
	RunRequest.start_level(_rampart_level())
	_make_resting()
	_begin(_terms(), 0)
	_form._end_wave()
	await get_tree().process_frame
	(_fight.get_node("%WaveStats") as PanelContainer).back_to_menu_requested.emit()
	assert_array(RunSave.all(PROFILE).keys()).contains_exactly_in_any_order(
			["zz_book/1", "zz_book/1/rampart"])
	var runs := RunSave.in_unit("zz_book", 1, PROFILE)
	assert_int(int(runs["waves"]["next_wave"])).is_equal(9)
	assert_int(int(runs["rampart"]["next_wave"])).is_equal(2)
	_fight.free()
	RunRequest.start_level(_rampart_level(), runs["rampart"])
	_make_resting()
	_begin(_terms(), 0)
	assert_int(_fight.wave).is_equal(2)
	assert_array(RunSave.all(PROFILE).keys()).contains_exactly(["zz_book/1"])


## Im Wehrgang wirken keine Zauber, sein Abschluss zeigt keinen Laden (ADR 0040, Punkt 9).
func test_the_rampart_has_no_spell_shop() -> void:
	var form := RampartForm.new()
	assert_bool(bool((form.presentation().get("stats", {}) as Dictionary).get("shop", true))).is_false()
	form.free()


## Ein neues Monster zeigt sich erst in seiner ersten Haltung, das alte ist sofort weg.
func test_a_spawned_monster_shows_up_posed() -> void:
	_build_full()
	var stage: RampartStage = _form._stage
	stage.spawn(MIDDLE)
	assert_int(stage._monsters.get_child_count()).is_equal(_form._slots.size())
	var root: Node3D = stage._on_slot[MIDDLE]["root"]
	assert_bool(root.visible).is_false()
	await get_tree().process_frame
	assert_bool(root.visible).is_true()
	var skeleton: Skeleton3D = stage._on_slot[MIDDLE]["skeleton"]
	var top := -INF
	for p in RampartStage._bone_points(skeleton):
		top = maxf(top, (skeleton.global_transform * p).y - root.global_position.y)
	assert_float(top).is_less(1.0)
