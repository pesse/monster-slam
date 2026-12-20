class_name RigAnimations
extends RefCounted
## Die geteilten Animationen der KayKit-Rigs „Medium“ und „Large“ (assets/models/animations/).
## Die Figuren bringen keine eigenen Animationen mit. Jede Rig-Datei wird einmal geladen
## und ihre Library zwischen allen Figuren geteilt: eine Änderung (etwa `loop_mode`) trifft alle.

const GENERAL := "res://assets/models/animations/Rig_Medium_General.glb"
const MOVEMENT := "res://assets/models/animations/Rig_Medium_MovementBasic.glb"
const RANGED := "res://assets/models/animations/Rig_Medium_CombatRanged.glb"
const TOOLS := "res://assets/models/animations/Rig_Medium_Tools.glb"
## Das Rig „Large“ (große Figuren wie der Golem, ADR 0041): eigene Knochen, eigene Dateien.
const LARGE_GENERAL := "res://assets/models/animations/Rig_Large_General.glb"
const LARGE_MOVEMENT := "res://assets/models/animations/Rig_Large_MovementBasic.glb"
## Wert von `rig` an einem Monster-Eintrag für das große Rig; ohne Feld gilt „Medium“.
const RIG_LARGE := "large"

static var _cache: Dictionary = {}


## Idle, Hit, Death, Spawn, Throw …
static func general() -> AnimationLibrary:
	return _library(GENERAL)


## Walking, Running, Jump …
static func movement() -> AnimationLibrary:
	return _library(MOVEMENT)


## Zielen, Schießen, Nachladen: einhändig, zweihändig, Bogen, Magie.
static func ranged() -> AnimationLibrary:
	return _library(RANGED)


## Idle, Hit, Death … des Rigs `rig` (leer oder RIG_LARGE).
static func general_of(rig: String) -> AnimationLibrary:
	return _library(LARGE_GENERAL) if rig == RIG_LARGE else general()


## Walking, Running … des Rigs `rig` (leer oder RIG_LARGE).
static func movement_of(rig: String) -> AnimationLibrary:
	return _library(LARGE_MOVEMENT) if rig == RIG_LARGE else movement()


## Werkzeug halten und benutzen: Holding, Chop, Dig, Fishing …
static func tools() -> AnimationLibrary:
	return _library(TOOLS)


static func _library(path: String) -> AnimationLibrary:
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path)
	var inst := scene.instantiate()
	var src := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var lib: AnimationLibrary = null
	if src != null and not src.get_animation_library_list().is_empty():
		lib = src.get_animation_library(src.get_animation_library_list()[0])
	inst.free()
	_cache[path] = lib
	return lib


## Hängt einen AnimationPlayer an `model_root`, dessen root_node auf das Modell zeigt, und
## gibt ihm die Libraries unter den Namen aus `libraries` (Name → Library).
static func attach_player(model_root: Node3D, libraries: Dictionary) -> AnimationPlayer:
	var anim := AnimationPlayer.new()
	model_root.add_child(anim)
	anim.root_node = anim.get_path_to(model_root)
	for lib_name in libraries:
		var lib: AnimationLibrary = libraries[lib_name]
		if lib != null:
			anim.add_animation_library(lib_name, lib)
	return anim
