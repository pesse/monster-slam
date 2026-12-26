@tool
extends SkeletonModifier3D
## Dreht einen Knochen nach der Animation weiter, in seinem eigenen Raum: nicken, Kopf
## schief legen, zeigen. Anders als BoneBend ein Wert je Knoten, damit er im
## AnimationPlayer Schlüsselbilder bekommen kann.

@export var bone := "head"
## Zusatzdrehung (Euler, Grad).
@export var turn := Vector3.ZERO


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var index := skeleton.find_bone(bone) if skeleton != null else -1
	if index < 0:
		return
	skeleton.set_bone_pose_rotation(index, skeleton.get_bone_pose_rotation(index)
			* Quaternion.from_euler(turn * PI / 180.0))
