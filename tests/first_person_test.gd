extends GdUnitTestSuite
## Die Ich-Sicht (Späher-Baum): Freischaltung, Laufen, „nur was im Bild ist" und die
## Maus bei offener Eingabe (die Eingabe selbst: answer_input_test.gd). Ohne Welle — geprüft werden die Regeln
## und die Eingabe für sich (kein Test fährt eine ganze Welle).

const AnswerInputScene := preload("res://scenes/ui/answer_input.tscn")
const WaveRunnerScript := preload("res://src/battle/wave_runner.gd")


func after_test() -> void:
	RunRequest.want_first_person(false)
	RunRequest.start_expert()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Die Vorliebe ist statisch und gälte sonst im nächsten Test (und im nächsten Kampf).
	FirstPersonView._preferred = FirstPersonView.Weapon.BOW
	Engine.time_scale = 1.0


# --- Freischaltung und Tempo ---------------------------------------------------

func test_unlocked_only_with_the_root_node() -> void:
	assert_bool(FirstPersonView.unlocked({})).is_false()
	assert_bool(FirstPersonView.unlocked({"walk_speed": 0.25})).is_false()
	assert_bool(FirstPersonView.unlocked({"first_person": 1.0})).is_true()


func test_walk_speed_adds_shares_on_the_base() -> void:
	assert_float(FirstPersonView.speed_for({})).is_equal_approx(FirstPersonView.BASE_SPEED, 0.001)
	assert_float(FirstPersonView.speed_for({"walk_speed": 0.5})).is_equal_approx(
			FirstPersonView.BASE_SPEED * 1.5, 0.001)


## Der Schalter ist nur ein Wunsch: er gilt mit gelerntem Knoten — für ein Level wie für
## den Expertenmodus (im Kampf lässt sich die Sicht ohnehin umschalten).
func test_run_request_needs_wish_and_skill() -> void:
	var skill := {"first_person": 1.0}
	RunRequest.start_level({"key": "t1", "book": "b", "unit": 1, "scope": []})
	assert_bool(RunRequest.first_person_with(skill)).is_false()
	RunRequest.want_first_person(true)
	assert_bool(RunRequest.first_person_with(skill)).is_true()
	assert_bool(RunRequest.first_person_with({})).is_false()
	RunRequest.start_expert()
	assert_bool(RunRequest.first_person_with(skill)).is_true()


## Im Debug-Build steht der Schalter immer da und gilt auch ohne Knoten — im
## veröffentlichten Build nur mit.
func test_debug_build_offers_it_without_the_skill() -> void:
	assert_bool(RunRequest.first_person_selectable_with({}, true)).is_true()
	assert_bool(RunRequest.first_person_selectable_with({}, false)).is_false()
	assert_bool(RunRequest.first_person_selectable_with({"first_person": 1.0}, false)).is_true()
	RunRequest.start_level({"key": "t1", "book": "b", "unit": 1, "scope": []})
	RunRequest.want_first_person(true)
	assert_bool(RunRequest.first_person_with({}, true)).is_true()
	assert_bool(RunRequest.first_person_with({}, false)).is_false()


# --- Sicht wechseln im Kampf -------------------------------------------------------

static func _key(code: Key, ctrl := false, echo := false) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	key.ctrl_pressed = ctrl
	key.echo = echo
	return key


## V wechselt die Sicht; Strg+V, gehaltene Taste und andere Buchstaben nicht.
func test_v_switches_the_view() -> void:
	assert_bool(WaveRunnerScript.view_key(_key(KEY_V))).is_true()
	assert_bool(WaveRunnerScript.view_key(_key(KEY_V, true))).is_false()
	assert_bool(WaveRunnerScript.view_key(_key(KEY_V, false, true))).is_false()
	assert_bool(WaveRunnerScript.view_key(_key(KEY_P))).is_false()
	var up := _key(KEY_V)
	up.pressed = false
	assert_bool(WaveRunnerScript.view_key(up)).is_false()


## F fragt „Schnell auflösen" (Strg+F auch bei offener Eingabe); Tab bleibt der Waffe.
func test_f_asks_for_fast_resolve() -> void:
	assert_int(WaveRunnerScript.fast_resolve_key(_key(KEY_F))).is_equal(1)
	assert_int(WaveRunnerScript.fast_resolve_key(_key(KEY_F, true))).is_equal(2)
	assert_int(WaveRunnerScript.fast_resolve_key(_key(KEY_F, false, true))).is_equal(0)
	assert_int(WaveRunnerScript.fast_resolve_key(_key(KEY_TAB))).is_equal(0)
	var shifted := _key(KEY_F)
	shifted.shift_pressed = true
	assert_int(WaveRunnerScript.fast_resolve_key(shifted)).is_equal(0)


## Das Auge steht neben der Pause, berührt weder sie noch „Schnell auflösen" und bleibt
## bei der kleinsten Bezugsgröße im Bild.
func test_view_button_sits_beside_pause() -> void:
	var host := auto_free(Control.new()) as Control
	host.size = Vector2(1152, 648)
	add_child(host)
	var view := (load("res://scenes/ui/view_button.tscn") as PackedScene).instantiate() as Control
	var pause := (load("res://scenes/ui/pause_button.tscn") as PackedScene).instantiate() as Control
	var fast := (load("res://scenes/ui/fast_resolve_button.tscn") as PackedScene).instantiate() as Control
	for node: Control in [view, pause, fast]:
		host.add_child(node)
	await await_idle_frame()
	var rect := view.get_rect()
	assert_bool(rect.intersects(pause.get_rect())).is_false()
	assert_bool(rect.intersects(fast.get_rect())).is_false()
	assert_float(rect.position.y).is_equal_approx(pause.get_rect().position.y, 0.5)
	assert_float(rect.end.x).is_less_equal(host.size.x)
	assert_float(rect.end.y).is_less_equal(host.size.y)
	assert_bool(view.is_in_group(WordPlates.KEEP_CLEAR_GROUP)).is_true()
	remove_child(host)


func test_charge_needs_its_node() -> void:
	assert_bool(FirstPersonView.charges_for({})).is_false()
	assert_bool(FirstPersonView.charges_for({"charge": 1.0})).is_true()
	assert_str(SkillTree.effect_label("charge", 1.0)).is_not_empty()


## Der Anlauf endet kurz VOR dem Monster, auf der Linie dorthin, und nie außerhalb des Felds.
func test_charge_stops_in_front_of_the_monster() -> void:
	var field := Rect2(-10.0, -25.0, 20.0, 30.0)
	var end := FirstPersonView.charge_end(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 1.0, -10.0), field)
	assert_vector(end).is_equal_approx(Vector3(0.0, 0.0, -10.0 + FirstPersonView.CHARGE_STOP),
			Vector3.ONE * 0.001)
	# Schon ganz nah: stehen bleiben statt zurückzuweichen.
	var near := Vector3(0.0, 0.0, -0.5)
	assert_vector(FirstPersonView.charge_end(Vector3.ZERO, near, field)).is_equal(Vector3.ZERO)
	var outside := FirstPersonView.charge_end(Vector3.ZERO, Vector3(0.0, 0.0, -60.0), field)
	assert_float(outside.z).is_equal(-25.0)


func test_charge_turns_towards_the_monster() -> void:
	assert_float(FirstPersonView.yaw_towards(Vector3.ZERO, Vector3(0.0, 0.0, -5.0))).is_equal_approx(0.0, 0.001)
	# Rechts (+x) liegt bei einem Gierwinkel von -90°.
	assert_float(FirstPersonView.yaw_towards(Vector3.ZERO, Vector3(5.0, 0.0, 0.0))).is_equal_approx(-PI / 2.0, 0.001)


## Das Standbild eines durchgelassenen Monsters (turn 0) fährt heran, ohne den Blick zur
## Mauer hinter dem Spieler zu drehen; das eines Schreibfehlers dreht zum Monster.
func test_the_leak_freeze_keeps_the_view() -> void:
	var camera := auto_free(Camera3D.new()) as Camera3D
	add_child(camera)
	var behind := Vector3(0.0, 0.0, 10.0)
	var still := WaveRunnerScript.spelling_zoom(camera, behind, 0.0)
	still.call(1.0)
	assert_vector(-camera.global_basis.z).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.001)
	assert_float(camera.fov).is_less(70.0)
	still.call(0.0)
	var turning := WaveRunnerScript.spelling_zoom(camera, Vector3(10.0, 0.0, 0.0))
	turning.call(1.0)
	assert_float((-camera.global_basis.z).x).is_greater(0.1)


## Der Anlauf kommt an, und ein zweiter Treffer während des ersten lässt den ersten sofort
## ankommen, statt ihn hängen zu lassen.
func test_charge_arrives_and_a_second_one_completes_the_first() -> void:
	var view := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(view)
	await await_idle_frame()
	var arrived: Array = []
	var first := func() -> void:
		await view.charge_at(Vector3(0.0, 0.0, -20.0))
		arrived.append("first")
	first.call()
	await await_idle_frame()
	assert_bool(view.is_charging()).is_true()
	await view.charge_at(Vector3(5.0, 0.0, -20.0))
	arrived.append("second")
	assert_array(arrived).contains_exactly(["first", "second"])
	assert_bool(view.is_charging()).is_false()
	assert_float(view.position.distance_to(Vector3(5.0, 0.0, -20.0))).is_less(FirstPersonView.CHARGE_STOP + 0.2)


# --- Bogen ------------------------------------------------------------------------

func test_bow_needs_its_node() -> void:
	assert_bool(FirstPersonView.bows_for({})).is_false()
	assert_bool(FirstPersonView.bows_for({"bow": 1.0})).is_true()
	assert_str(SkillTree.effect_label("bow", 1.0)).is_not_empty()


## Der Explosionspfeil ist ein eigener Knoten und keine Waffe: Tab geht weiter nur Bogen
## und Sturmangriff durch.
func test_the_explosive_arrow_needs_its_node() -> void:
	assert_bool(FirstPersonView.explodes_for({})).is_false()
	assert_bool(FirstPersonView.explodes_for({"bow": 1.0, "explosive_arrow": 1.0})).is_true()
	assert_array(FirstPersonView.weapons_for({"bow": 1.0, "explosive_arrow": 1.0})) \
			.is_equal([FirstPersonView.Weapon.BOW])
	assert_str(SkillTree.effect_label("explosive_arrow", 1.0)).is_not_empty()


## Tab geht nur die gelernten Waffen durch; ohne zwei bleibt es bei der einen.
func test_tab_cycles_the_learned_weapons() -> void:
	var both := FirstPersonView.weapons_for({"bow": 1.0, "charge": 1.0})
	assert_array(both).contains_exactly([FirstPersonView.Weapon.BOW, FirstPersonView.Weapon.CHARGE])
	assert_int(FirstPersonView.next_weapon(both, FirstPersonView.Weapon.BOW)).is_equal(FirstPersonView.Weapon.CHARGE)
	assert_int(FirstPersonView.next_weapon(both, FirstPersonView.Weapon.CHARGE)).is_equal(FirstPersonView.Weapon.BOW)
	var one := FirstPersonView.weapons_for({"charge": 1.0})
	assert_int(FirstPersonView.next_weapon(one, FirstPersonView.Weapon.CHARGE)).is_equal(FirstPersonView.Weapon.CHARGE)
	assert_array(FirstPersonView.weapons_for({})).is_empty()
	assert_int(FirstPersonView.next_weapon([], FirstPersonView.Weapon.NONE)).is_equal(FirstPersonView.Weapon.NONE)


## Die gewählte Waffe gilt auch im nächsten Kampf, wenn sie dort gelernt ist.
func test_the_chosen_weapon_carries_over() -> void:
	var view := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(view)
	await await_idle_frame()
	view.weapons = FirstPersonView.weapons_for({"bow": 1.0, "charge": 1.0})
	assert_int(view.weapon).is_equal(FirstPersonView.Weapon.BOW)
	view.switch_weapon()
	assert_int(view.weapon).is_equal(FirstPersonView.Weapon.CHARGE)
	var next := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(next)
	await await_idle_frame()
	next.weapons = FirstPersonView.weapons_for({"bow": 1.0, "charge": 1.0})
	assert_int(next.weapon).is_equal(FirstPersonView.Weapon.CHARGE)
	# Nur den Bogen gelernt: dann eben der.
	next.weapons = FirstPersonView.weapons_for({"bow": 1.0})
	assert_int(next.weapon).is_equal(FirstPersonView.Weapon.BOW)


## Ein Fehlschuss geht sichtbar neben dem Monster vorbei, nicht durch es hindurch, und
## landet dahinter am Boden.
func test_a_miss_passes_beside_the_monster() -> void:
	var from := Vector3(0.0, 2.0, 0.0)
	var target := Vector3(3.0, 1.2, -15.0)
	for side: float in [-1.0, 1.0]:
		var end := FirstPersonView.miss_end(from, target, side)
		assert_float(end.y).is_equal(0.0)
		var flat_from := Vector2(from.x, from.z)
		var flat_end := Vector2(end.x, end.z)
		var flat_target := Vector2(target.x, target.z)
		assert_float(flat_from.distance_to(flat_end)).is_greater(flat_from.distance_to(flat_target))
		var closest := Geometry2D.get_closest_point_to_segment(flat_target, flat_from, flat_end)
		assert_float(closest.distance_to(flat_target)).is_greater(FirstPersonView.MISS_WIDE * 0.9)


## Ohne Fadenkreuz zielt ein Fehlschuss auf das Monster nächst der Bildmitte.
func test_a_miss_aims_at_the_monster_nearest_the_centre() -> void:
	var points: Array[Vector3] = [Vector3(8.0, 0.0, -10.0), Vector3(1.0, 0.0, -20.0), Vector3(-6.0, 0.0, -6.0)]
	assert_int(FirstPersonView.nearest_to_view(Vector3.ZERO, Vector3.FORWARD, points)).is_equal(1)
	var none: Array[Vector3] = []
	assert_int(FirstPersonView.nearest_to_view(Vector3.ZERO, Vector3.FORWARD, none)).is_equal(-1)


## Die Bahn beginnt und endet, wo sie soll, und steigt dazwischen.
func test_the_arrow_path_arcs_from_start_to_end() -> void:
	var from := Vector3(0.0, 2.0, 0.0)
	var to := Vector3(0.0, 1.0, -20.0)
	assert_vector(Arrow.path_point(from, to, 1.0, 0.0)).is_equal_approx(from, Vector3.ONE * 0.001)
	assert_vector(Arrow.path_point(from, to, 1.0, 1.0)).is_equal_approx(to, Vector3.ONE * 0.001)
	assert_float(Arrow.path_point(from, to, 1.0, 0.5).y).is_equal_approx(2.5, 0.001)
	assert_float(Arrow.path_direction(from, to, 1.0, 0.0).y).is_greater(0.0)


## Die Spannung kommt nur aus den Buchstaben: gedeckelt, und gesenkt wieder entspannt.
func test_the_bow_draws_with_the_keys_and_relaxes() -> void:
	var bow := auto_free(Bow.new()) as Bow
	add_child(bow)
	await await_idle_frame()
	bow.pull()
	await await_millis(150)
	assert_float(bow.draw).is_equal(0.0)
	bow.set_raised(true)
	for i in 30:
		bow.pull()
	await await_millis(300)
	assert_float(bow.draw).is_equal_approx(1.0, 0.001)
	bow.release()
	await await_millis(200)
	assert_float(bow.draw).is_equal_approx(0.0, 0.001)
	bow.set_raised(false)
	assert_bool(bow.is_raised()).is_false()


## Vor einem Treffer zeigt der Bogen kurz aufs Ziel und geht danach in seine Lage zurück —
## auch wenn er während des Schwenks gesenkt wird.
func test_the_bow_swings_to_the_target_and_back() -> void:
	var holder := auto_free(Node3D.new()) as Node3D
	add_child(holder)
	var bow := Bow.new()
	holder.add_child(bow)
	await await_idle_frame()
	bow.set_raised(true)
	await await_millis(300)
	var target := bow.global_position + Vector3(6.0, 0.0, -10.0)
	bow.swing_to(target)
	bow.set_raised(false)
	await await_millis(int((Bow.SWING_TIME + 0.03) * 1000.0))
	var facing := -bow.global_basis.z.normalized()
	assert_float(facing.dot((target - bow.global_position).normalized())).is_greater(0.99)
	assert_bool(bow.is_swinging()).is_true()
	await await_millis(int((Bow.SWING_HOLD + 0.45) * 1000.0))
	assert_bool(bow.is_swinging()).is_false()
	assert_vector(bow.position).is_equal_approx(Bow.LOWERED_POS, Vector3.ONE * 0.01)


## Ein Treffer geht in den Kopf: bei jeder Art mit Modell über der Körpermitte, auf die ein
## Fehlschuss zielt, und unter dem Schild darüber.
func test_a_hit_aims_at_the_head() -> void:
	for def in FxWarmup.monster_defs():
		var monster := auto_free(FxWarmup.MONSTER_SCENE.instantiate()) as Monster
		monster.setup(def, {"prompt": "x"}, 1000.0, 0.0)
		add_child(monster)
		var head := monster.head_height()
		assert_float(head).override_failure_message("%s: Kopf bei %.2f" % [def.get("id"), head]) \
				.is_greater(preload("res://src/battle/wave_runner.gd").ARROW_AIM_Y + 1.0)
		assert_float(head).override_failure_message("%s: Kopf bei %.2f" % [def.get("id"), head]) \
				.is_less(7.0)


## Ein Treffer fliegt gerader und schneller als ein Fehlschuss.
func test_a_hit_flies_straighter_and_faster() -> void:
	assert_float(FirstPersonView.HIT_LIFT).is_less(FirstPersonView.ARROW_LIFT)
	assert_float(FirstPersonView.arrow_time(30.0, FirstPersonView.HIT_SPEED, FirstPersonView.HIT_MAX_TIME)) \
			.is_less(FirstPersonView.arrow_time(30.0))


## Der Pfeil kommt auch in der tiefsten Zeitlupe nach der Wanduhr an.
func test_the_arrow_arrives_in_slow_motion() -> void:
	var view := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(view)
	await await_idle_frame()
	view.weapons = FirstPersonView.weapons_for({"bow": 1.0})
	Engine.time_scale = 0.05
	var t0 := Time.get_ticks_msec()
	await view.shoot_at(Vector3(0.0, 1.2, -30.0))
	Engine.time_scale = 1.0
	assert_int(Time.get_ticks_msec() - t0).is_less(int(FirstPersonView.ARROW_MAX_TIME * 1000.0) + 300)


## Treffer und Fehlschuss klingen beim Loslassen der Sehne.
func test_the_bow_sounds_on_every_shot() -> void:
	var view := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(view)
	await await_idle_frame()
	view.weapons = FirstPersonView.weapons_for({"bow": 1.0})
	Sfx.last_played = &""
	await view.shoot_at(Vector3(0.0, 1.2, -30.0))
	assert_str(String(Sfx.last_played)).is_equal("bow_shot")
	Sfx.last_played = &""
	await view.shoot_past(null)
	assert_str(String(Sfx.last_played)).is_equal("bow_shot")


func test_new_effects_have_labels() -> void:
	assert_str(SkillTree.effect_label("first_person", 1.0)).is_not_empty()
	assert_str(SkillTree.effect_label("walk_speed", 0.25)).contains("25")


# --- Laufen ----------------------------------------------------------------------

func test_forward_follows_the_yaw() -> void:
	var ahead := FirstPersonView.walk_direction(Vector2(0.0, 1.0), 0.0)
	assert_vector(ahead).is_equal_approx(Vector3(0.0, 0.0, -1.0), Vector3.ONE * 0.001)
	# Um 90° nach links gedreht blickt man nach -x.
	var turned := FirstPersonView.walk_direction(Vector2(0.0, 1.0), PI / 2.0)
	assert_vector(turned).is_equal_approx(Vector3(-1.0, 0.0, 0.0), Vector3.ONE * 0.001)
	var right := FirstPersonView.walk_direction(Vector2(1.0, 0.0), 0.0)
	assert_vector(right).is_equal_approx(Vector3(1.0, 0.0, 0.0), Vector3.ONE * 0.001)


## Schräg ist nicht schneller als geradeaus.
func test_diagonal_is_not_faster() -> void:
	var diag := FirstPersonView.walk_direction(Vector2(1.0, 1.0), 0.3)
	assert_float(diag.length()).is_equal_approx(1.0, 0.001)
	assert_vector(FirstPersonView.walk_direction(Vector2.ZERO, 0.3)).is_equal(Vector3.ZERO)


func test_the_field_holds_the_player() -> void:
	var bounds := Rect2(-10.0, -25.0, 20.0, 30.0)
	var out := FirstPersonView.clamp_to(bounds, Vector3(40.0, 2.0, -90.0))
	assert_float(out.x).is_equal(10.0)
	assert_float(out.z).is_equal(-25.0)
	assert_float(out.y).is_equal(2.0)


# --- Sichtbar ------------------------------------------------------------------

func test_sees_what_is_in_front_not_behind() -> void:
	var view := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(view)
	await await_idle_frame()
	var cam := view.camera
	var eye := cam.global_position
	assert_bool(FirstPersonView.sees(cam, eye + Vector3(0.0, 0.0, -10.0))).is_true()
	assert_bool(FirstPersonView.sees(cam, eye + Vector3(0.0, 0.0, 10.0))).is_false()
	assert_bool(FirstPersonView.sees(cam, eye + Vector3(30.0, 0.0, -1.0))).is_false()


func test_marker_points_to_the_side_of_a_monster_behind() -> void:
	var view := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(view)
	await await_idle_frame()
	var cam := view.camera
	var behind_right := cam.global_position + Vector3(2.0, 0.0, 10.0)
	assert_float(OffscreenMarkers.edge_direction(cam, behind_right).x).is_greater(0.0)
	var behind_left := cam.global_position + Vector3(-2.0, 0.0, 10.0)
	assert_float(OffscreenMarkers.edge_direction(cam, behind_left).x).is_less(0.0)


func test_marker_sits_on_the_edge() -> void:
	var rect := Rect2(0.0, 0.0, 200.0, 100.0)
	assert_vector(OffscreenMarkers.edge_point(rect, Vector2.RIGHT)).is_equal(Vector2(200.0, 50.0))
	assert_vector(OffscreenMarkers.edge_point(rect, Vector2.UP)).is_equal(Vector2(100.0, 0.0))


# --- Eingabe und Maus ----------------------------------------------

func _enter() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	return key


## Bei offener Eingabe ist die Maus frei — für „Schnell auflösen"; beim Laufen gefangen.
func test_mouse_is_free_while_typing() -> void:
	var view := auto_free(preload("res://scenes/battle/first_person_view.tscn").instantiate()) as FirstPersonView
	add_child(view)
	var input := auto_free(AnswerInputScene.instantiate()) as LineEdit
	add_child(input)
	await await_idle_frame()
	input.set("first_person", true)
	view.answer_input = input
	view.set_active(true)
	assert_bool(view.mouse_captured()).is_true()
	input.call("_input", _enter())
	assert_bool(view.mouse_captured()).is_false()
	input.text_submitted.emit("")
	assert_bool(view.mouse_captured()).is_true()
	view.set_active(false)
