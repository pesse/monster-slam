extends GdUnitTestSuite
## Der Wehrgang (scenes/battle/rampart_fight.tscn, ADR 0035) — mit erfundenen Begriffen,
## ohne Buchung in Lernstand, Erfahrung und Wallet.

const SCENE := "res://scenes/battle/rampart_fight.tscn"

var _fight: Control


func _terms() -> Array:
	var out: Array = []
	for id in ["a", "b", "c", "d", "e", "f"]:
		out.append({"id": "term.zz.%s" % id, "term": "Begriff %s" % id,
				"definition": "Beschreibung %s" % id, "topic": "topic.zz.t"})
	return out


func _build(tier := 0) -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin(_terms(), tier)
	_fight._select(0)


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
	assert_int(_fight._next_slot(_fight._selected, 1)).is_equal(0)


func test_a_wrong_card_hurts_the_wall_and_the_monster_stays() -> void:
	_build()
	var wrong := _wrong_index()
	await _fight.choose(wrong)
	assert_int(_fight.hp).is_equal(_fight.max_hp - _fight.MISS_DAMAGE)
	assert_int(GameState.fortress_health).is_equal(_fight.hp)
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
	assert_int(_fight.hp).is_equal(_fight.max_hp)
	assert_int(GameState.monsters_defeated).is_equal(1)
	assert_bool(_fight.booked[0]["correct"]).is_true()


func test_the_wall_falls() -> void:
	_build()
	_fight.hp = _fight.MISS_DAMAGE
	await _fight.choose(_wrong_index())
	assert_bool(_fight.over()).is_true()
	assert_int(_fight.hp).is_equal(0)


func test_no_terms_no_monsters() -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin([])
	assert_int(_fight.standing()).is_equal(0)


## Jede Festungsstufe trägt den Spieler: die Kamera steht über der Festung, jedes Monster ist
## frei zu sehen (kein Teil der Festung zwischen Auge und Monster) und sein Kopf im Bild.
func test_every_fortress_tier_gives_a_clear_view() -> void:
	for tier in FortressTier.MAX_TIER + 1:
		_build(tier)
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
			var head := stage.head_point(slot)
			assert_bool(screen.has_point(head))\
					.override_failure_message("Stufe %d: Kopf %d bei %s" % [tier, slot, head]).is_true()
		_fight.free()


## Wie im Kampf: jede Stufe gibt der Mauer 25 HP mehr (FortressTier.health_bonus).
func test_the_wall_grows_with_the_tier() -> void:
	_build(0)
	var base: int = _fight.max_hp
	_fight.free()
	_build(FortressTier.MAX_TIER)
	assert_int(_fight.max_hp).is_equal(base + FortressTier.health_bonus(FortressTier.MAX_TIER))
	assert_int(GameState.fortress_max_health).is_equal(_fight.max_hp)


## Ein Klick auf ein Monster wählt es, auch in der hinteren Reihe.
func test_a_click_on_a_monster_selects_it() -> void:
	_build()
	var stage: RampartStage = _fight._stage
	for slot in RampartStage.SLOTS.size():
		var at: Vector2 = RampartStage.SLOTS[slot]
		var camera: Camera3D = stage.get_node("%Camera")
		var body: Vector2 = (stage.head_point(slot) + camera.unproject_position(
				Vector3(at.x, 0.0, at.y))) * 0.5
		assert_int(stage.slot_at(body)).is_equal(slot)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = body
		_fight._gui_input(click)
		assert_int(_fight._selected).is_equal(slot)
	assert_int(stage.slot_at(Vector2(2, 2))).is_equal(-1)


## Der Bolzen eines Monsters startet vorn an seiner Armbrust, nicht an der Hand.
func test_the_bolt_leaves_from_the_crossbow_muzzle() -> void:
	_build()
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
	_build()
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
