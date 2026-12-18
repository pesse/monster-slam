extends GdUnitTestSuite
## Das Vorwärmen beim Kampfstart (FxWarmup): es stellt auf, wartet und räumt wieder ab —
## im Kampf bleibt davon nichts stehen, das man sähe oder das mitspielte.

const MONSTER_DEF := {"id": "zz-warm", "model": "res://assets/models/monsters/Skeleton_Minion.glb"}


func test_run_leaves_nothing_visible_behind() -> void:
	var parent: Node3D = auto_free(Node3D.new())
	add_child(parent)
	var label := Label3D.new()
	await FxWarmup.run(parent, Vector3.ZERO, [MONSTER_DEF], [label])
	await get_tree().process_frame
	for child in parent.get_children():
		# Übrig bleibt nur die Explosion, die ihren eigenen Timer abwartet — unsichtbar.
		assert_object(child).is_instanceof(Explosion)
		assert_bool((child as Node3D).visible).is_false()
	assert_bool(is_instance_valid(label)).is_false()
	remove_child(parent)


## Die Monster stehen: ohne Tempo erreichen sie die Festung nie und melden nichts.
func test_warm_monsters_never_reach_the_fortress() -> void:
	var reached := [0]
	var count := func(_d: Dictionary, _t: Dictionary, _dmg: int) -> void: reached[0] += 1
	EventBus.monster_reached_fortress.connect(count)
	var parent: Node3D = auto_free(Node3D.new())
	add_child(parent)
	await FxWarmup.run(parent, Vector3.ZERO, [MONSTER_DEF])
	EventBus.monster_reached_fortress.disconnect(count)
	assert_int(reached[0]).is_equal(0)
	remove_child(parent)


## Wer den Kampf mitten im Vorwärmen verlässt, gibt `parent` frei: der Rest bleibt liegen.
func test_run_stops_when_the_parent_is_gone() -> void:
	var parent := Node3D.new()
	add_child(parent)
	var extras: Array[Node3D] = []
	for i in 12:
		extras.append(Label3D.new())
	var last := extras.back() as Node3D
	FxWarmup.run(parent, Vector3.ZERO, [MONSTER_DEF], extras)
	parent.free()
	for i in FxWarmup.BATCHES + FxWarmup.FRAMES + 2:
		await get_tree().process_frame
	assert_bool(is_instance_valid(last)).is_false()


func test_point_in_view_keeps_what_the_camera_sees() -> void:
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	camera.position = Vector3(0.0, 0.0, 10.0)
	assert_vector(FxWarmup.point_in_view(camera, Vector3.ZERO)).is_equal(Vector3.ZERO)
	var behind := FxWarmup.point_in_view(camera, Vector3(0.0, 0.0, 30.0))
	assert_float(behind.z).is_less(10.0)
	remove_child(camera)


func test_run_reports_progress_from_zero_to_one() -> void:
	var parent: Node3D = auto_free(Node3D.new())
	add_child(parent)
	var seen: Array[float] = []
	FxWarmup.progress = func(k: float) -> void: seen.append(k)
	var extras: Array[Node3D] = []
	for i in 12:
		extras.append(Label3D.new())
	await FxWarmup.run(parent, Vector3.ZERO, [MONSTER_DEF], extras)
	FxWarmup.progress = Callable()
	assert_float(seen.front()).is_equal(0.0)
	assert_float(seen.back()).is_equal(1.0)
	for i in range(1, seen.size()):
		assert_float(seen[i]).is_greater_equal(seen[i - 1])
	# Mehr als Anfang und Ende: der Balken bewegt sich dazwischen.
	assert_int(seen.size()).is_greater(3)
	remove_child(parent)


func test_hidden_point_lies_under_the_ground_in_view() -> void:
	var camera: Camera3D = auto_free(Camera3D.new())
	add_child(camera)
	camera.position = Vector3(0.0, 10.0, 10.0)
	camera.look_at(Vector3.ZERO)
	var point := FxWarmup.hidden_point(camera)
	assert_float(point.y).is_equal_approx(-FxWarmup.HIDDEN_DEPTH, 0.001)
	assert_bool(camera.is_position_in_frustum(point)).is_true()
	# Der Blick in den Himmel sieht keinen Boden.
	camera.look_at(Vector3(0.0, 20.0, 0.0))
	assert_bool(FxWarmup.hidden_point(camera).is_finite()).is_false()
	remove_child(camera)


func test_run_hidden_leaves_nothing_behind() -> void:
	var parent: Node3D = auto_free(Node3D.new())
	add_child(parent)
	var camera := Camera3D.new()
	parent.add_child(camera)
	camera.position = Vector3(0.0, 10.0, 10.0)
	camera.look_at(Vector3.ZERO)
	var label := Label3D.new()
	await FxWarmup.run_hidden(parent, camera, [label])
	await get_tree().process_frame
	assert_bool(is_instance_valid(label)).is_false()
	assert_array(parent.get_children()).is_equal([camera])
	remove_child(parent)


func test_specimens_only_for_the_effects_asked() -> void:
	var none := SpellFx.specimens(Vector3.ZERO, PackedStringArray())
	assert_array(none).is_empty()
	var frost := SpellFx.specimens(Vector3.ZERO, PackedStringArray(["freeze"]))
	assert_int(frost.size()).is_equal(1)
	assert_object(frost[0]).is_instanceof(FrostShell)
	for node in frost:
		node.free()
	var all := SpellFx.specimens(Vector3.ZERO)
	assert_int(all.size()).is_greater(1)
	for node in all:
		node.free()
