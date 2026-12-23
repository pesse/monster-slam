extends GdUnitTestSuite
## Der Kampfstart: Sprüche hinter dem Schleier (WarmupProgress) und die Kamerafahrten, die
## genau im Kampfblick enden.

const FIRST_PERSON_SCENE := preload("res://scenes/battle/first_person_view.tscn")


func test_next_line_never_repeats_and_stays_in_range() -> void:
	var last := -1
	for roll in 200:
		var line := WarmupProgress.next_line(last, 5, roll * 7919)
		assert_int(line).is_between(0, 4)
		assert_int(line).is_not_equal(last)
		last = line


func _rig() -> Array:
	var pivot: Node3D = auto_free(Node3D.new())
	var camera := Camera3D.new()
	pivot.add_child(camera)
	var sun: DirectionalLight3D = auto_free(DirectionalLight3D.new())
	BattleScenery.setup_view(pivot, camera, sun)
	return [pivot, camera, sun, BattleScenery.flight_environment(Environment.new())]


func _fly(rig: Array, t: float) -> Transform3D:
	BattleScenery.flight_view(rig[0], rig[1], rig[2], rig[3], 34.0, t)
	return (rig[0] as Node3D).transform * (rig[1] as Camera3D).transform


func test_iso_flight_ends_in_the_battle_view() -> void:
	var rig := _rig()
	var camera: Camera3D = rig[1]
	var home := camera.transform
	var sun_turn := (rig[2] as DirectionalLight3D).rotation
	var start := _fly(rig, 0.0)
	assert_int(camera.projection).is_equal(Camera3D.PROJECTION_FRUSTUM)
	assert_vector(start.origin).is_equal_approx(BattleScenery.FLIGHT_AT[0], Vector3.ONE * 0.001)
	_fly(rig, 1.0)
	assert_int(camera.projection).is_equal(Camera3D.PROJECTION_ORTHOGONAL)
	assert_float(camera.size).is_equal_approx(34.0, 0.001)
	assert_bool(camera.transform.is_equal_approx(home)).is_true()
	assert_float(camera.far).is_equal(BattleScenery.SHADOW_DISTANCE)
	assert_float((rig[2] as DirectionalLight3D).directional_shadow_fade_start) \
			.is_equal_approx(BattleScenery.SHADOW_FADE_START, 0.0001)
	assert_vector((rig[2] as DirectionalLight3D).rotation).is_equal(sun_turn)


## Kurz vor dem Umschalten zeigt die Perspektive fast dasselbe wie der Kampfblick.
func test_iso_flight_flattens_before_it_switches() -> void:
	var rig := _rig()
	var camera: Camera3D = rig[1]
	for i in 200:
		_fly(rig, i / 200.0)
		assert_float(camera.size / camera.near).is_between(0.001, 2.0)
	var view := _fly(rig, 0.999)
	for z: float in [BattleScenery.SPAWN_Z, BattleScenery.GOAL_Z]:
		var local := view.affine_inverse() * Vector3(0.0, 0.0, z)
		var shown := local.y / (-local.z * camera.size * 0.5 / camera.near)
		var pivot: Node3D = rig[0]
		var flat := (pivot.transform.affine_inverse() * Vector3(0.0, 0.0, z)).y / 17.0
		assert_float(shown).is_equal_approx(flat, 0.01)


## Die Schatten blenden nach einem Anteil der Tiefe aus; das Feld bleibt auch davor, wenn die
## Kamera in die Ferne rückt.
func test_the_field_keeps_its_shadows_during_the_iso_flight() -> void:
	var rig := _rig()
	var sun: DirectionalLight3D = rig[2]
	for i in 201:
		var view := _fly(rig, i / 200.0)
		var fade := sun.directional_shadow_max_distance * sun.directional_shadow_fade_start
		for z: float in [BattleScenery.SPAWN_Z, BattleScenery.GOAL_Z]:
			assert_float(-(view.affine_inverse() * Vector3(0.0, 0.0, z)).z).is_less(fade - 100.0)


## Beide Fahrten gehen über die Burg (20 m hoch, höchste Stufe), ohne sie, die Mauer oder
## die Baumreihe am Bahnrand zu streifen.
func test_flights_pass_over_the_fortress() -> void:
	var tails := [[BattleScenery.FLIGHT_AT_ISO, BattleScenery.FLIGHT_LOOK_ISO, Vector3(39.0, 32.0, 36.0)],
			[BattleScenery.FLIGHT_AT_FIRST, BattleScenery.FLIGHT_LOOK_FIRST, Vector3(0.0, 2.2, 14.5)]]
	for tail: Array in tails:
		var over := false
		var at: Vector3 = BattleScenery.FLIGHT_AT[0]
		for i in range(1, 201):
			var next := BattleScenery.fortress_flight(BattleScenery.flight_ease(i / 200.0),
					tail[0], tail[1], tail[2], Vector3.ZERO).origin
			assert_float(next.distance_to(at)).is_less(1.5)
			at = next
			var behind_wall := at.z > BattleScenery.GOAL_Z - 0.5
			if behind_wall and absf(at.x) < 5.0:
				over = true
				assert_float(at.y).is_greater(21.0)
			elif behind_wall and absf(at.x) < 20.0:
				assert_float(at.y).is_greater(11.0)
			if at.z < BattleScenery.GOAL_Z and at.y < 8.0:
				assert_float(absf(at.x)).is_less(7.5)
		assert_bool(over).is_true()


## Wehrgang: erst mit Blick auf die Festung, dann im Flug gleichmäßig umgedreht
## bis genau auf den Blick nach Hause.
func test_approach_looks_at_the_fortress_and_turns_in_flight() -> void:
	var from := Vector3(6.0, 5.0, -16.0)
	var focus := Vector3(0.0, 3.0, 6.0)
	var home := Vector3(0.0, 2.0, 0.0)
	for t in [0.0, BattleScenery.APPROACH_LOOK]:
		var view := BattleScenery.approach(t, from, focus, home, -0.1, 0.0)
		var ahead := -view.basis.z
		assert_float(ahead.dot((focus - view.origin).normalized())).is_greater(0.999)
	var last := BattleScenery.approach(0.0, from, focus, home, -0.1, 0.0)
	for i in range(1, 41):
		var view := BattleScenery.approach(i / 40.0, from, focus, home, -0.1, 0.0)
		# Kein Sprung im Blick: höchstens 15° je Vierzigstel.
		assert_float((-view.basis.z).angle_to(-last.basis.z)).is_less(deg_to_rad(15.0))
		last = view
	var middle := BattleScenery.approach(0.6, from, focus, home, -0.1, 0.0)
	assert_vector(middle.origin).is_not_equal(home)
	assert_vector(last.origin).is_equal_approx(home, Vector3.ONE * 0.001)
	assert_vector(last.basis.get_euler()).is_equal_approx(Vector3(-0.1, 0.0, 0.0),
			Vector3.ONE * 0.001)


func test_first_person_flight_ends_at_the_eyes() -> void:
	var view: FirstPersonView = auto_free(FIRST_PERSON_SCENE.instantiate())
	add_child(view)
	var rotation := view.camera.rotation
	# Die Maus hat den Blick hinter dem Schleier gedreht.
	view._set_yaw(2.0)
	view.fly(0.0)
	assert_float(view.camera.position.y).is_greater(FirstPersonView.EYE_HEIGHT)
	view.fly(1.0)
	assert_vector(view.camera.position).is_equal_approx(
			Vector3(0.0, FirstPersonView.EYE_HEIGHT, 0.0), Vector3.ONE * 0.001)
	assert_vector(view.camera.rotation).is_equal_approx(rotation, Vector3.ONE * 0.001)
	assert_float(view.rotation.y).is_equal(0.0)
	assert_float(view.camera.fov).is_equal_approx(70.0, 0.001)
	remove_child(view)
