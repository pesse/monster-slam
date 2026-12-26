@tool
class_name CutsceneStage
extends Node3D
## Wurzel einer Cutscene-Szene (scenes/cutscenes/). Der Ablauf steht im AnimationPlayer
## „Ablauf“ und lässt sich im Editor durchfahren; dieses Skript schaltet die Kamera um und stellt die
## Kulisse auf.

## Landschaft samt Himmel und Licht (scenes/cutscenes/sets/, gebaut von
## cutscene_set_forge). Alle Kulissen haben dieselben Bodenhöhen, der Ablauf passt auf jede.
@export var scenery: PackedScene:
	set(value):
		scenery = value
		if is_node_ready():
			_place_scenery()

## Welche Kamera unter „Kameras“ das Bild zeigt, von oben gezählt ab 0. Schnitte sind
## Schlüsselbilder auf diesem Wert.
@export var shot := 0:
	set(value):
		shot = value
		_cut()


## Die Animation des Ablaufs im AnimationPlayer „Ablauf“.
const CLIP := &"plan"

var _set: Node

@onready var flow: AnimationPlayer = $Ablauf


func _ready() -> void:
	_place_scenery()
	_cut()


## Ohne `owner`, damit der Editor die Kulisse nicht in die Cutscene speichert.
func _place_scenery() -> void:
	if _set != null:
		remove_child(_set)
		_set.queue_free()
		_set = null
	if scenery != null:
		_set = scenery.instantiate()
		add_child(_set)


## Die Zeitpunkte (s), zu denen die Kamera wechselt, dazu der Anfang.
func cut_times() -> Array[float]:
	var out: Array[float] = [0.0]
	var clip := flow.get_animation(CLIP)
	var track := clip.find_track(^".:shot", Animation.TYPE_VALUE)
	if track >= 0:
		for i in clip.track_get_key_count(track):
			var at := clip.track_get_key_time(track, i)
			if not at in out:
				out.append(at)
	return out


func _cut() -> void:
	var cameras := get_node_or_null("Kameras")
	if cameras == null or shot < 0 or shot >= cameras.get_child_count():
		return
	var camera := cameras.get_child(shot) as Camera3D
	if camera != null and camera.is_inside_tree():
		camera.make_current()
