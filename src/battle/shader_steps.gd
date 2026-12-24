class_name ShaderSteps
extends RefCounted
## Zerlegt das erste Zeichnen in Schritte mit je einer neuen Shader-Sorte, damit der
## Ladebalken zwischen ihnen weiterläuft (FightFrame.open, Fight). Jeder Schritt ist ein Bild.


## Deckt alles Sichtbare unter `root` Sorte für Sorte auf und meldet nach jedem Schritt
## `report` (k: float von 0 bis 1). Danach hat jeder Knoten wieder seine `layers`.
static func reveal(root: Node, report: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var layers := {}
	var groups := {}
	for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree():
			continue
		layers[node] = node.layers
		node.layers = 0
		_add(groups, geometry_key(node), node)
	# Ein Bild ohne Landschaft: Himmel und Nachbearbeitung.
	report.call(1.0 / (groups.size() + 1))
	await tree.process_frame
	var done := 1
	for key: String in groups:
		if not is_instance_valid(root) or not root.is_inside_tree():
			return
		for node: Variant in groups[key]:
			if is_instance_valid(node):
				(node as GeometryInstance3D).layers = layers[node]
		done += 1
		report.call(float(done) / (groups.size() + 1))
		await tree.process_frame


## Zündet `systems` Sorte für Sorte und meldet wie `reveal`.
static func emit(systems: Array[GPUParticles2D], report: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var groups := {}
	for system in systems:
		_add(groups, material_key(system.process_material), system)
	var done := 0
	for key: String in groups:
		for system: Variant in groups[key]:
			if is_instance_valid(system):
				(system as GPUParticles2D).restart()
				(system as GPUParticles2D).emitting = true
		done += 1
		report.call(float(done) / groups.size())
		await tree.process_frame


## Die Sorte eines Knotens: Art und die Materialien aller Flächen.
static func geometry_key(node: GeometryInstance3D) -> String:
	var keys := PackedStringArray([node.get_class(), material_key(node.material_overlay)])
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		mesh = (node as MultiMeshInstance3D).multimesh.mesh
	elif node is CPUParticles3D:
		mesh = (node as CPUParticles3D).mesh
	if node.material_override != null or mesh == null:
		keys.append(material_key(node.material_override))
		return "|".join(keys)
	var surfaces := {}
	for i in mesh.get_surface_count():
		var material := mesh.surface_get_material(i)
		if node is MeshInstance3D:
			material = (node as MeshInstance3D).get_active_material(i)
		surfaces[material_key(material)] = true
	var sorted := surfaces.keys()
	sorted.sort()
	keys.append_array(PackedStringArray(sorted))
	return "|".join(keys)


## Gleich für Materialien, die denselben Shader ergeben: beim ShaderMaterial der Shader, sonst
## Schalter und Auswahlen, bei Partikeln auch, welche Texturen gesetzt sind.
static func material_key(material: Material) -> String:
	if material == null:
		return ""
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		return "" if shader == null else str(shader.get_rid().get_id())
	var parts := PackedStringArray([material.get_class()])
	for property in material.get_property_list():
		var name := str(property["name"])
		if not int(property["usage"]) & PROPERTY_USAGE_STORAGE or name == "render_priority" \
				or name.begins_with("resource_"):
			continue
		match int(property["type"]):
			TYPE_BOOL, TYPE_INT:
				parts.append(str(int(material.get(name))))
			TYPE_OBJECT:
				if material is ParticleProcessMaterial:
					parts.append(str(int(material.get(name) != null)))
	return ",".join(parts)


static func _add(groups: Dictionary, key: String, node: Node) -> void:
	if not groups.has(key):
		groups[key] = []
	(groups[key] as Array).append(node)
