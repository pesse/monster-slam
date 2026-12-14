class_name Crossbow
## Eine Armbrust aus Quadern für die Monster des Wehrgangs (ADR 0035), Low-Poly wie die
## Modelle. Gebaut für den Knochen `handslot.r` der Skelette: Schaft längs +z, Bogen quer.

const WOOD := Color(0.42, 0.27, 0.15)
const IRON := Color(0.35, 0.36, 0.4)
const STRING := Color(0.85, 0.82, 0.72)


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Crossbow"
	# Maße in m am Modell vor dessen Skalierung (model_scale 2.4).
	_box(root, Vector3(0.05, 0.05, 0.42), Vector3(0.0, 0.0, 0.1), WOOD)
	_box(root, Vector3(0.36, 0.03, 0.04), Vector3(0.0, 0.0, 0.29), IRON)
	_box(root, Vector3(0.34, 0.006, 0.006), Vector3(0.0, 0.01, 0.22), STRING)
	_box(root, Vector3(0.04, 0.09, 0.05), Vector3(0.0, -0.06, 0.0), WOOD)
	return root


static func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = at
	inst.material_override = Arrow.material(color)
	parent.add_child(inst)
