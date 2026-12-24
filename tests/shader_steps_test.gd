extends GdUnitTestSuite
## Das schrittweise Aufdecken hinter dem Ladebalken (ShaderSteps).

var _seen: Array[float] = []


func before_test() -> void:
	_seen.clear()


func _report(k: float) -> void:
	_seen.append(k)


func _box(material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.material_override = material
	return node


func _glass() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func test_reveal_steps_per_kind_and_restores_the_layers() -> void:
	var root: Node3D = auto_free(Node3D.new())
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.RED
	var nodes: Array[MeshInstance3D] = [_box(red), _box(StandardMaterial3D.new()), _box(_glass())]
	nodes[1].layers = 5
	for node in nodes:
		root.add_child(node)
	var hidden := _box(_glass())
	hidden.visible = false
	hidden.layers = 3
	root.add_child(hidden)
	add_child(root)
	ShaderSteps.reveal(root, _report)
	assert_array(nodes.map(func(n: MeshInstance3D) -> int: return n.layers)).is_equal([0, 0, 0])
	for i in 5:
		await get_tree().process_frame
	assert_array(nodes.map(func(n: MeshInstance3D) -> int: return n.layers)).is_equal([1, 5, 1])
	assert_int(hidden.layers).is_equal(3)
	# Leeres Bild, zweimal undurchsichtig zusammen, Glas.
	assert_int(_seen.size()).is_equal(3)
	assert_float(_seen.back()).is_equal(1.0)
	remove_child(root)


func test_reveal_stops_when_the_scene_is_gone() -> void:
	var root := Node3D.new()
	root.add_child(_box(null))
	root.add_child(_box(_glass()))
	add_child(root)
	ShaderSteps.reveal(root, _report)
	root.free()
	for i in 4:
		await get_tree().process_frame
	assert_int(_seen.size()).is_equal(1)


func test_emit_lights_every_system() -> void:
	var systems: Array[GPUParticles2D] = []
	for gravity: float in [1.0, 2.0]:
		var system: GPUParticles2D = auto_free(GPUParticles2D.new())
		system.emitting = false
		var material := ParticleProcessMaterial.new()
		material.gravity = Vector3(0.0, gravity, 0.0)
		system.process_material = material
		add_child(system)
		systems.append(system)
	(systems[1].process_material as ParticleProcessMaterial).scale_curve = CurveTexture.new()
	await ShaderSteps.emit(systems, _report)
	assert_array(_seen).is_equal([0.5, 1.0])
	for system in systems:
		assert_bool(system.emitting).is_true()
		remove_child(system)
