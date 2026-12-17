extends GdUnitTestSuite
## Der Wehrgang (scenes/battle/rampart_fight.tscn, ADR 0035) — mit erfundenen Begriffen,
## ohne Buchung in Lernstand, Erfahrung und Wallet.

const SCENE := "res://scenes/battle/rampart_fight.tscn"

## Der Platz, der in jeder Welle besetzt ist.
const MIDDLE := 3

var _fight: Control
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


func _terms(count := 6) -> Array:
	var out: Array = []
	for id in "abcdefghijklmnopqrstuvwxyz".left(count):
		out.append({"id": "term.zz.%s" % id, "term": "Begriff %s" % id,
				"definition": "Beschreibung %s" % id, "topic": "topic.zz.t"})
	return out


func _build(tier := 0) -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin(_terms(), tier)
	_fight._select(MIDDLE)


## Wie `_build`, aber mit einem Monster auf jedem Platz: die letzte Welle.
func _build_full(tier := 0) -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin(_terms(20), tier)
	_fight._slots.clear()
	_fight.wave = _fight.MAX_WAVES - 1
	_fight._start_wave()


func _mouse(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	_fight._gui_input(event)


func _drag(from: Vector2, by: Vector2) -> void:
	_mouse(from, true)
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = from + by
	event.relative = by
	_fight._gui_input(event)
	_mouse(from + by, false)


## Ein Punkt auf dem Monster: zwischen Kopf und Füßen.
func _body_of(slot: int) -> Vector2:
	var stage: RampartStage = _fight._stage
	var at: Vector2 = RampartStage.SLOTS[slot]
	var camera: Camera3D = stage.get_node("%Camera")
	return (stage.head_point(slot) + camera.unproject_position(Vector3(at.x, 0.0, at.y))) * 0.5


func _wait_for_turn() -> void:
	await get_tree().create_timer(RampartStage.TURN_TIME + 0.1).timeout


## Die erste falsche, noch nicht gesperrte Karte des gewählten Monsters.
func _wrong_index() -> int:
	var answer := int(_fight.selected_question()["answer"])
	for i in 4:
		if i != answer and not _fight.is_locked(i):
			return i
	return -1


func test_a_wave_puts_five_monsters_up() -> void:
	_build()
	assert_int(_fight.standing()).is_equal(5)
	assert_int((_fight.selected_question()["options"] as Array).size()).is_equal(4)


## Eine neue Welle wählt kein Monster vor; erst ein Klick oder eine Pfeiltaste zeigt eine Frage.
func test_a_new_wave_selects_no_monster() -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin(_terms(), 0)
	assert_int(_fight._selected).is_equal(-1)
	assert_dict(_fight.selected_question()).is_empty()
	assert_int(_fight._next_slot(_fight._selected, 1)).is_equal(1)
	assert_int(_fight._next_slot(_fight._selected, -1)).is_equal(5)


func test_a_wrong_card_hurts_the_wall_and_the_monster_stays() -> void:
	_build()
	var wrong := _wrong_index()
	await _fight.choose(wrong)
	assert_int(GameState.fortress_health).is_equal(
			GameState.fortress_max_health - _fight.MISS_DAMAGE)
	assert_int(_fight.standing()).is_equal(5)
	assert_array(_fight.booked).has_size(1)
	assert_bool(_fight.booked[0]["correct"]).is_false()


## Nur der erste Versuch je Monster zählt; ein späterer Treffer bucht nichts mehr.
func test_only_the_first_try_is_booked() -> void:
	_build()
	var q: Dictionary = _fight.selected_question()
	var wrong := _wrong_index()
	await _fight.choose(wrong)
	assert_str(_fight.selected_question()["learnable_id"]).is_equal(q["learnable_id"])
	assert_bool(_fight.is_locked(wrong)).is_true()
	await _fight.choose(wrong)
	assert_array(_fight.booked).has_size(1)
	await _fight.choose(int(q["answer"]))
	assert_array(_fight.booked).has_size(1)
	assert_int(_fight.standing()).is_equal(4)


func test_a_right_card_fells_the_monster() -> void:
	_build()
	var q: Dictionary = _fight.selected_question()
	await _fight.choose(int(q["answer"]))
	assert_int(_fight.standing()).is_equal(4)
	assert_int(_fight._selected).is_equal(-1)
	assert_int(GameState.fortress_health).is_equal(GameState.fortress_max_health)
	assert_int(GameState.monsters_defeated).is_equal(1)
	assert_bool(_fight.booked[0]["correct"]).is_true()


func test_the_wall_falls() -> void:
	_build()
	GameState.fortress_health = _fight.MISS_DAMAGE
	await _fight.choose(_wrong_index())
	assert_bool(_fight.over()).is_true()
	assert_int(GameState.fortress_health).is_equal(0)


func test_no_terms_no_monsters() -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin([])
	assert_int(_fight.standing()).is_equal(0)


## Jede Festungsstufe trägt den Spieler: die Kamera steht über der Festung, jedes Monster ist
## frei zu sehen (kein Teil der Festung zwischen Auge und Monster). Gewählt steht es
## waagerecht in der Bildmitte, der Kopf über der Frageblase.
func test_every_fortress_tier_gives_a_clear_view() -> void:
	for tier in FortressTier.MAX_TIER + 1:
		_build_full(tier)
		var stage: RampartStage = _fight._stage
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
			_fight._select(slot)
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
	var stage: RampartStage = _fight._stage
	for slot in RampartStage.SLOTS.size():
		var body := _body_of(slot)
		assert_int(stage.slot_at(body)).is_equal(slot)
		_mouse(body, true)
		_mouse(body, false)
		assert_int(_fight._selected).is_equal(slot)
	assert_int(stage.slot_at(Vector2(2, 2))).is_equal(-1)


## Der Bolzen eines Monsters startet vorn an seiner Armbrust, nicht an der Hand.
func test_the_bolt_leaves_from_the_crossbow_muzzle() -> void:
	_build_full()
	var stage: RampartStage = _fight._stage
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
	var stage: RampartStage = _fight._stage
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


## Nach je zwei Wellen steht ein Monster mehr da.
func test_every_second_wave_adds_a_monster() -> void:
	_build()
	var sizes: Array = range(1, _fight.MAX_WAVES + 1).map(func(n): return _fight.wave_size(n))
	assert_array(sizes).contains_exactly([5, 5, 6, 6, 7, 7])
	_fight.free()
	_build_full()
	assert_int(_fight.standing()).is_equal(7)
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
	var camera: Camera3D = _fight._stage.get_node("%Camera")
	await _wait_for_turn()
	var from := _body_of(MIDDLE)
	_drag(from, Vector2(120, 0))
	assert_int(_fight._selected).is_equal(-1)
	assert_float(_body_of(MIDDLE).x - from.x).is_between(90.0, 150.0)
	_drag(from, Vector2(100000, 100000))
	var home: Vector2 = _fight._stage._look_home
	assert_float(camera.rotation.y).is_equal_approx(home.y + RampartStage.PAN_YAW, 0.001)
	assert_float(camera.rotation.x).is_equal_approx(home.x + RampartStage.PAN_PITCH, 0.001)


## Der Knopf steht nur da, solange keins gewählt ist, und geht vom zuletzt gewählten weiter.
func test_the_next_monster_button() -> void:
	_build_full()
	var button: Button = _fight.get_node("%NextMonster")
	assert_bool(button.visible).is_true()
	button.pressed.emit()
	assert_int(_fight._selected).is_equal(0)
	assert_bool(button.visible).is_false()
	_fight._select(MIDDLE)
	_fight.choose(int(_fight.selected_question()["answer"]))
	assert_bool(button.visible).is_false()
	await _fight._stage.impact
	await get_tree().process_frame
	assert_bool(button.visible).is_true()
	button.pressed.emit()
	assert_int(_fight._selected).is_equal(MIDDLE + 1)


## Ein Thema fragt nur seine Begriffe; falsche Karten dürfen aus der ganzen Unit kommen.
func test_a_topic_asks_only_its_terms() -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	var terms := _terms()
	terms[4]["topic"] = "topic.zz.u"
	terms[5]["topic"] = "topic.zz.u"
	_fight.begin(terms, 0, ["topic.zz.u"])
	assert_int(_fight._pool.size()).is_equal(4)
	for q: Dictionary in _fight._pool:
		assert_str(str(q["term"]["topic"])).is_equal("topic.zz.u")


func _xp_popups() -> Array:
	return _fight._stage.get_children().filter(func(n: Node) -> bool: return n is XpPopup)


func test_a_first_try_hit_shows_its_xp_at_the_monster() -> void:
	_build()
	await _fight.choose(int(_fight.selected_question()["answer"]))
	var popups := _xp_popups()
	assert_array(popups).has_size(1)
	assert_int(_fight._wave_xp).is_between(Experience.MONSTER_XP_MIN, Experience.MONSTER_XP_MAX)
	assert_str((popups[0] as XpPopup).text).is_equal("+%d XP" % _fight._wave_xp)


func test_a_hit_after_a_miss_shows_no_xp() -> void:
	_build()
	var answer := int(_fight.selected_question()["answer"])
	await _fight.choose(_wrong_index())
	await _fight.choose(answer)
	assert_array(_xp_popups()).is_empty()
	assert_int(_fight._wave_xp).is_equal(0)


## Der Abschluss nennt die XP der Welle und den Stand im Level, einen Aufstieg nur, wenn es
## einen gab. Das Level am Anfang der Welle wird gesetzt, gebucht wird nichts.
func test_the_wave_end_names_xp_and_level() -> void:
	_build()
	_fight._wave_xp = 37
	_fight._end_wave()
	var progress := PlayerLevel.progress()
	var label: Label = _fight.get_node("%EndXp")
	assert_str(label.text).is_equal("+37 XP · Level %d, %d / %d XP bis Level %d" % [
			progress["level"], progress["xp_in_level"], progress["xp_for_level_up"],
			int(progress["level"]) + 1])
	assert_bool((_fight.get_node("%EndLevel") as Label).visible).is_false()
	_fight._level_at_start = PlayerLevel.level - 1
	_fight._end_wave()
	assert_bool((_fight.get_node("%EndLevel") as Label).visible).is_true()
	assert_str((_fight.get_node("%EndLevel") as Label).text) \
			.contains("Level %d erreicht" % PlayerLevel.level).contains("Skillpunkt")


func test_a_fallen_wall_still_names_the_xp_of_the_wave() -> void:
	_build()
	await _fight.choose(int(_fight.selected_question()["answer"]))
	var earned: int = _fight._wave_xp
	_fight._select(_fight._next_slot(-1, 1))
	GameState.fortress_health = _fight.MISS_DAMAGE
	await _fight.choose(_wrong_index())
	assert_bool(_fight.over()).is_true()
	assert_str((_fight.get_node("%EndXp") as Label).text).starts_with("+%d XP" % earned)


## Der höchste Abschluss (Aufstieg und Kiste) passt ins kleinste Fenster.
func test_the_tallest_wave_end_fits_the_smallest_window() -> void:
	_build()
	_fight._level_at_start = PlayerLevel.level - 1
	_fight._wave_score = 500
	_fight._wave_correct = 5
	_fight._end_wave()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool((_fight.get_node("%ChestRow") as Control).visible).is_true()
	var card: Control = _fight.get_node("WaveEnd/Card")
	assert_float(card.size.y).is_less_equal(648.0)
	assert_float(card.size.x).is_less_equal(1152.0)


func test_a_felled_monster_sounds_like_in_battle() -> void:
	_build()
	Sfx.last_played = &""
	await _fight.choose(int(_fight.selected_question()["answer"]))
	assert_str(String(Sfx.last_played)).is_equal("monster_kill")


func test_a_falling_skeleton_rattles() -> void:
	_build()
	Sfx.last_played = &""
	await _fight._stage.shoot(1)
	assert_str(String(Sfx.last_played)).is_equal("skeleton_fall")


func test_the_crossbow_sounds_on_release() -> void:
	_build()
	Sfx.last_played = &""
	await _fight._stage.fire_back(1)
	assert_str(String(Sfx.last_played)).is_equal("crossbow_shot")


## Erst die falsche Karte, beim Einschlag des Bolzens dann die Mauer.
func test_a_wrong_card_sounds_before_the_bolt_hits() -> void:
	_build()
	Sfx.last_played = &""
	_fight.choose(_wrong_index())
	assert_str(String(Sfx.last_played)).is_equal("wrong_answer")
	await _fight._stage.impact
	await get_tree().process_frame
	assert_str(String(Sfx.last_played)).is_equal("fortress_hit")


func test_the_end_of_a_wave_and_of_the_wall_sound() -> void:
	_build()
	_fight._end_wave()
	assert_str(String(Sfx.last_played)).is_equal("wave_cleared")
	_fight._lose()
	assert_str(String(Sfx.last_played)).is_equal("fortress_destroyed")


## Die Uhr misst je Welle, vom Aufstellen bis zum Abschluss oder zur Niederlage.
func test_the_clock_runs_from_wave_start_to_wave_end() -> void:
	_build()
	var clock: BattleClock = _fight._battle_clock
	assert_str(clock.kind).is_equal("rampart")
	assert_bool(clock.emit_events).is_false()
	assert_bool(clock.is_running()).is_true()
	_fight._end_wave()
	assert_bool(clock.is_running()).is_false()
	_fight._start_wave()
	assert_bool(clock.is_running()).is_true()
	_fight._lose()
	assert_bool(clock.is_running()).is_false()


func test_the_clock_waits_while_the_leave_question_is_open() -> void:
	_build()
	await _fight.choose(_wrong_index())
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
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin([])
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
	while _fight.standing() > 0:
		_fight._select(_fight._next_slot(-1, 1))
		var answer := int(_fight.selected_question()["answer"])
		if _fight.standing() == 1:
			_fight.choose(answer)
			await get_tree().create_timer(_fight.LAST_XP_TIME + 3.0).timeout
		else:
			await _fight.choose(answer)


func test_a_flawless_wave_shows_every_card_before_the_chest() -> void:
	_build()
	await _clear_wave()
	assert_bool(_reveal().visible).is_true()
	assert_bool((_fight.get_node("%WaveEnd") as Control).visible).is_false()
	assert_str((_reveal().get_node("%Progress") as Label).text).is_equal("Karte 1 / 5")
	assert_bool((_reveal().get_node("%NextBtn") as Button).disabled).is_false()
	assert_bool((_reveal().get_node("%FlagBtn") as Button).visible).is_false()
	(_reveal().get_node("%ContinueBtn") as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(_reveal().visible).is_false()
	assert_bool((_fight.get_node("%WaveEnd") as Control).visible).is_true()


## Die Karte zeigt die gestellte Frage und die richtige Antwort, nicht die gewählte.
func test_the_card_shows_the_asked_question_and_the_right_answer() -> void:
	_build()
	var q: Dictionary = _fight.selected_question()
	GameState.fortress_health = _fight.MISS_DAMAGE
	await _fight.choose(_wrong_index())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_str(_text("Type")).is_equal(str(_fight.ASK[q["direction"]]))
	assert_str(_text("Prompt")).is_equal(str(q["prompt"]))
	assert_str(_text("Primary")).is_equal(str(q["options"][q["answer"]]))
	assert_bool((_card().get_node("%Source") as Label).visible).is_false()


## Fällt die Mauer, kommt nur, was einen Versuch hatte; der Rest bleibt verborgen.
func test_a_fallen_wall_reveals_only_tried_questions() -> void:
	_build()
	await _fight.choose(int(_fight.selected_question()["answer"]))
	_fight._select(_fight._next_slot(-1, 1))
	GameState.fortress_health = _fight.MISS_DAMAGE
	await _fight.choose(_wrong_index())
	assert_bool(_reveal().visible).is_true()
	assert_bool((_fight.get_node("%WaveEnd") as Control).visible).is_false()
	assert_array(_fight._played).has_size(2)
	assert_array(_fight._played.map(func(i): return i["leaked"])).contains_exactly([false, true])


## Ein zweiter Versuch macht aus einer falschen Frage keine richtige.
func test_a_miss_stays_a_miss_in_the_reveal() -> void:
	_build()
	var answer := int(_fight.selected_question()["answer"])
	await _fight.choose(_wrong_index())
	await _fight.choose(answer)
	assert_array(_fight._played).has_size(1)
	assert_bool(_fight._played[0]["leaked"]).is_true()


func test_a_new_wave_starts_with_no_cards() -> void:
	_build()
	await _fight.choose(int(_fight.selected_question()["answer"]))
	_fight._slots.clear()
	_fight._start_wave()
	assert_array(_fight._played).is_empty()


## Während der Frage steht das Lernziel nirgends, auf der Karte danach schon.
func test_the_objective_shows_only_with_the_solution() -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	var terms := _terms()
	for term: Dictionary in terms:
		term["objective_entry"] = {"id": "zz4:FL-9.9.9", "level": "K3", "title": "Beispielabschnitt"}
		term["source"] = {"title": "Musterlehrplan", "version": "1.0"}
	_fight.begin(terms, 0)
	_fight._select(MIDDLE)
	for label: Label in _fight.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			assert_str(label.text).not_contains("FL-9.9.9")
	GameState.fortress_health = _fight.MISS_DAMAGE
	await _fight.choose(_wrong_index())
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
	GameState.fortress_health = _fight.MISS_DAMAGE
	await _fight.choose(_wrong_index())
	var before: int = _fight._selected
	_fight._over = false
	_fight._step(1)
	assert_int(_fight._selected).is_equal(before)


# --- Fähigkeiten und Schaden je Welle (Issue #92) ----------------------------------

func _build_with(skills: Array) -> void:
	SkillBook.unlocked = PackedStringArray(skills)
	_build()


func test_the_damage_grows_with_the_wave() -> void:
	_build()
	var damages: Array = range(1, _fight.MAX_WAVES + 1).map(func(n): return _fight.miss_damage(n))
	assert_array(damages).contains_exactly([10, 14, 18, 22, 26, 30])
	_fight.free()
	_build_full()
	_fight._select(MIDDLE)
	await _fight.choose(_wrong_index())
	assert_int(GameState.fortress_health).is_equal(GameState.fortress_max_health - 30)


func test_armor_takes_the_bolt_first() -> void:
	_build_with(["skill.armor.root"])
	assert_int(GameState.fortress_armor).is_equal(10)
	GameState.fortress_armor = 4
	await _fight.choose(_wrong_index())
	assert_int(GameState.fortress_armor).is_equal(0)
	assert_int(GameState.fortress_health).is_equal(GameState.fortress_max_health - 6)
	# Durchgelassen ist im Wehrgang keiner.
	assert_int(GameState.monsters_leaked).is_equal(0)


func test_every_wave_repairs_the_armor() -> void:
	_build_with(["skill.armor.root", "skill.armor.gate"])
	GameState.fortress_armor = 0
	_fight._slots.clear()
	_fight._start_wave()
	assert_int(GameState.fortress_armor).is_equal(GameState.fortress_armor_regen)
	assert_int(GameState.fortress_armor).is_greater(0)


## Geheilt wird im ersten Versuch, auch ohne Fähigkeit um den Grundwert.
func test_only_a_first_try_hit_heals() -> void:
	_build()
	GameState.fortress_health = 50
	await _fight.choose(int(_fight.selected_question()["answer"]))
	assert_int(GameState.fortress_health).is_equal(50 + GameState.FORTRESS_BASE_HEAL_PER_CORRECT)
	_fight._select(_fight._next_slot(-1, 1))
	var answer := int(_fight.selected_question()["answer"])
	await _fight.choose(_wrong_index())
	var after_miss := GameState.fortress_health
	await _fight.choose(answer)
	assert_int(GameState.fortress_health).is_equal(after_miss)


func test_the_healing_skill_heals_more() -> void:
	_build_with(["skill.heal.root"])
	GameState.fortress_health = 50
	await _fight.choose(int(_fight.selected_question()["answer"]))
	assert_int(GameState.fortress_health).is_equal(50 + GameState.FORTRESS_BASE_HEAL_PER_CORRECT + 1)


func _blasts() -> Array:
	return _fight._stage.get_children().filter(func(n: Node) -> bool: return n is Blast)


## Nur das getroffene Monster fällt; die Nachbarn zucken.
func test_the_explosive_arrow_fells_only_its_target() -> void:
	_build_with(["skill.scout.blast"])
	assert_bool(_fight._stage.explosive).is_true()
	await get_tree().create_timer(2.5).timeout
	await _fight.choose(int(_fight.selected_question()["answer"]))
	assert_array(_blasts()).has_size(1)
	assert_int(_fight.standing()).is_equal(4)
	for slot: int in [2, 4]:
		var anim: AnimationPlayer = _fight._stage._on_slot[slot]["anim"]
		assert_str(str(anim.current_animation)).is_equal(str(RampartStage.HIT))
	assert_bool(_fight._stage.has_monster(1)).is_true()


func test_without_the_skill_nothing_explodes() -> void:
	_build()
	await _fight.choose(int(_fight.selected_question()["answer"]))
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
			"wave_cleared", "monster_defeated", "fortress_damaged", "item_reviewed"]
	var taps := {}
	for entry in EventBus.get_signal_list():
		var id := str(entry["name"])
		if id in signals:
			var tap := (func(a = null, b = null, _c = null) -> void:
				_seen.append(id)
				_args[id] = [a, b])
			taps[id] = tap
			EventBus.connect(id, tap)
	var before := SessionLog.sessions().size()
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	add_child(_fight)
	_fight.begin(_terms(), 0)
	_fight._select(MIDDLE)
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
		var answer := int(_fight.selected_question()["answer"])
		await _fight.choose(_wrong_index())
		await _fight.choose(answer)
		_fight._select(_fight._next_slot(-1, 1))
		await _fight.choose(int(_fight.selected_question()["answer"])))
	assert_str(SessionLog.kind_of(session)).is_equal(SessionLog.KIND_RAMPART)
	assert_int(int(session["answers"])).is_equal(2)
	assert_int(int(session["correct"])).is_equal(1)
	assert_int(int(session["waves_cleared"])).is_equal(0)
	assert_int(int(session["ended_at"])).is_greater(0)
	assert_array(_seen).contains_exactly(
			["run_started", "wave_started", "rampart_answered", "rampart_answered", "run_ended"])
	assert_dict(_args["run_started"][0]).is_equal(FightKinds.RAMPART)


func test_a_run_without_an_answer_is_no_session() -> void:
	var session := await _booked_run(func() -> void: pass)
	assert_dict(session).is_empty()


func test_a_fallen_wall_ends_the_session_once() -> void:
	var session := await _booked_run(func() -> void:
		GameState.fortress_health = 1
		await _fight.choose(_wrong_index()))
	assert_int(int(session["answers"])).is_equal(1)
	assert_bool(bool(session["last_wave_won"])).is_false()
	assert_array(_seen).contains_exactly(
			["run_started", "wave_started", "rampart_answered", "run_ended"])
	var summary: Dictionary = _args["run_ended"][0]
	assert_str(str(summary["kind"])).is_equal("rampart")
	assert_bool(bool(summary["last_wave_won"])).is_false()


func test_a_won_wave_counts_and_leaving_after_it_ends_the_session() -> void:
	var session := await _booked_run(func() -> void:
		await _fight.choose(int(_fight.selected_question()["answer"]))
		_fight._end_wave())
	assert_int(int(session["waves_cleared"])).is_equal(1)
	assert_bool(bool(session["last_wave_won"])).is_true()
	assert_int(int(session["monsters_defeated"])).is_equal(0)


## Eine gewonnene Welle meldet sich wie im Wellenkampf, mit den Tatsachen und dem Merkmal
## der Form (ADR 0040).
func test_a_won_wave_sends_wave_cleared_as_a_choice() -> void:
	await _booked_run(func() -> void:
		await _fight.choose(_wrong_index())
		await _fight.choose(int(_fight.selected_question()["answer"]))
		_fight._end_wave())
	assert_array(_seen).contains(["wave_cleared"])
	var result: Dictionary = _args["wave_cleared"][1]
	assert_str(str(_args["wave_cleared"][0])).is_equal("rampart_1")
	assert_str(str(result["kind"])).is_equal("rampart")
	assert_str(str(result["answer_mode"])).is_equal(FightKinds.CHOICE)
	assert_bool(bool(result["damaged"])).is_true()
	assert_int(int(result["correct"])).is_equal(0)
	assert_int(int(result["missed"])).is_equal(1)
	assert_int(int(result["fortress_health"])).is_equal(GameState.fortress_health)
