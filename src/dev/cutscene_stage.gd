@tool
extends Node3D
## Wurzel einer Cutscene-Szene (scenes/dev/cutscenes/). Der Ablauf steht im AnimationPlayer
## „Ablauf“ und lässt sich im Editor durchfahren; dieses Skript schaltet nur die Kamera um.

## Welche Kamera unter „Kameras“ das Bild zeigt, von oben gezählt ab 0. Schnitte sind
## Schlüsselbilder auf diesem Wert.
@export var shot := 0:
	set(value):
		shot = value
		_cut()


func _ready() -> void:
	_cut()


func _cut() -> void:
	var cameras := get_node_or_null("Kameras")
	if cameras == null or shot < 0 or shot >= cameras.get_child_count():
		return
	var camera := cameras.get_child(shot) as Camera3D
	if camera != null and camera.is_inside_tree():
		camera.make_current()
