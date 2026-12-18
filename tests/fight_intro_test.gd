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


func test_iso_flight_ends_in_the_battle_view() -> void:
	var pivot: Node3D = auto_free(Node3D.new())
	var camera := Camera3D.new()
	pivot.add_child(camera)
	var sun: DirectionalLight3D = auto_free(DirectionalLight3D.new())
	BattleScenery.setup_view(pivot, camera, sun)
	var rotation := pivot.rotation_degrees
	var position := pivot.position
	BattleScenery.flight_view(pivot, camera, 30.0, 0.0)
	assert_vector(pivot.position).is_not_equal(position)
	assert_float(camera.size).is_less(30.0)
	BattleScenery.flight_view(pivot, camera, 30.0, 1.0)
	assert_vector(pivot.rotation_degrees).is_equal_approx(rotation, Vector3.ONE * 0.001)
	assert_vector(pivot.position).is_equal_approx(position, Vector3.ONE * 0.001)
	assert_float(camera.size).is_equal_approx(30.0, 0.001)


## Die Fahrt beginnt nie weiter als der Kampfblick: weiter reicht das Gelände nicht.
func test_iso_flight_never_shows_more_than_the_battle_view() -> void:
	var pivot: Node3D = auto_free(Node3D.new())
	var camera := Camera3D.new()
	pivot.add_child(camera)
	for i in 11:
		BattleScenery.flight_view(pivot, camera, 30.0, i / 10.0)
		assert_float(camera.size).is_less_equal(30.0)


## Ich-Sicht und Wehrgang: erst mit Blick auf die Festung, dann im Flug gleichmäßig umgedreht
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
	view.fly(0.0)
	assert_float(view.camera.position.y).is_greater(FirstPersonView.EYE_HEIGHT)
	view.fly(1.0)
	assert_vector(view.camera.position).is_equal_approx(
			Vector3(0.0, FirstPersonView.EYE_HEIGHT, 0.0), Vector3.ONE * 0.001)
	assert_vector(view.camera.rotation).is_equal_approx(rotation, Vector3.ONE * 0.001)
	remove_child(view)
