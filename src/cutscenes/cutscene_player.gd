class_name CutscenePlayer
extends CanvasLayer
## Spielt eine Cutscene über der laufenden Szene, in einer eigenen 3D-Welt (ADR 0044). Laden
## und Vorwärmen geschehen hinter einem Ladebalken oder schon früher (`prepare`). Solange sie
## steht, bekommt nichts darunter Tasten oder Klicks. Ebene unter AchievementToast, damit der
## Erfolg darüber erscheint.

const SCENE := "res://scenes/cutscenes/cutscene_player.tscn"
## Ab- und Aufblenden (s).
const FADE_S := 0.3
## So lange (s) überspringt noch nichts, damit das Enter der letzten Antwort nicht zählt.
const SKIP_GRACE_S := 1.0
## So viele Bilder steht beim Vorwärmen jede Einstellung.
const WARM_FRAMES := 2
## Anteile des Ladebalkens: bis hier das Laden, bis dort das erste Zeichnen, der Rest sind die
## übrigen Einstellungen.
const LOAD_SHARE := 0.3
const DRAW_SHARE := 0.9

## Die Cutscene beginnt; vorher war nur Schwarz zu sehen.
signal started()
signal finished()
signal _ended()

## Vorbereitete Szenen, Pfad -> PackedScene. Gehalten, damit ihre Shader übersetzt bleiben.
static var _prepared := {}

var _skippable := false
## Das Bild darunter, solange sein 3D aus ist, und ob es das schon vorher war.
var _host: Viewport
var _host_3d_off := false
var _holds_music := false

@onready var _view: SubViewport = %View
@onready var _picture: Control = %Picture
@onready var _cover: ColorRect = %Cover
@onready var _hint: Label = %SkipHint
@onready var _loading: WarmupProgress = %Loading


## Spielt die Cutscene der Unit über `host` und merkt sie als gesehen, wenn die Unit ganz
## gemeistert ist. Kehrt nach dem Aufblenden zurück, ohne Cutscene sofort.
static func play_unit(host: Node, book: String, unit: int) -> void:
	var id := UnitCutscene.id_for(book, unit)
	if id.is_empty():
		return
	var player := (load(SCENE) as PackedScene).instantiate() as CutscenePlayer
	host.add_child(player)
	if UnitCutscene.is_due(book, unit):
		player.started.connect(AchievementBook.note_cutscene.bind(book, unit))
	player.play(UnitCutscene.scene_path(id), UnitCutscene.scenery_path(book, unit))
	await player.finished
	player.queue_free()


## Lädt und wärmt die Cutscene der Unit vor, für eine Stelle, an der ein Ruckler nicht
## auffällt; `report` (k: float von 0 bis 1) bekommt den Stand. Danach beginnt `play_unit` ohne
## Ladebalken.
static func prepare(host: Node, book: String, unit: int, report := Callable()) -> void:
	var id := UnitCutscene.id_for(book, unit)
	var scenery := UnitCutscene.scenery_path(book, unit)
	if id.is_empty() or _is_prepared(UnitCutscene.scene_path(id), scenery):
		return
	var player := (load(SCENE) as PackedScene).instantiate() as CutscenePlayer
	host.add_child(player)
	await player._set_up(UnitCutscene.scene_path(id), scenery, report)
	player.queue_free()


static func _is_prepared(scene_path: String, set_path: String) -> bool:
	return _prepared.has(scene_path) and (set_path.is_empty() or _prepared.has(set_path))


func play(scene_path: String, set_path := "") -> void:
	_hold_music(true)
	if not _is_prepared(scene_path, set_path):
		_loading.start()
	await _fade(1.0)
	var stage := await _set_up(scene_path, set_path, _loading.set_progress)
	if stage == null:
		push_error("Cutscene fehlt: " + scene_path)
	_loading.hide()
	if stage != null:
		await _perform(stage)
	_hold_music(false)
	await _fade(0.0)
	finished.emit()


## Stellt die Cutscene auf und wärmt sie vor, ohne dass man sie sieht; null ohne Szene.
## `report` wie bei `prepare`.
func _set_up(scene_path: String, set_path: String, report := Callable()) -> CutsceneStage:
	var tell := func(k: float) -> void:
		if report.is_valid():
			report.call(k)
	var first := not _is_prepared(scene_path, set_path)
	var half := LOAD_SHARE * 0.5
	var scene := await _load(scene_path, func(k: float) -> void: tell.call(k * half))
	var scenery: PackedScene = null
	if not set_path.is_empty():
		scenery = await _load(set_path, func(k: float) -> void: tell.call(half + k * half))
	if scene == null:
		return null
	var stage := scene.instantiate() as CutsceneStage
	if scenery != null:
		stage.scenery = scenery
	_view.msaa_3d = GraphicsQuality.msaa()
	# Sichtbar, aber durchsichtig: das Bild bekommt so schon seine richtige Größe.
	_picture.modulate.a = 0.0
	_picture.show()
	_view.add_child(stage)
	for world: WorldEnvironment in stage.find_children("*", "WorldEnvironment", true, false):
		GraphicsQuality.apply_environment(world)
	await _warm_up(stage, first, tell)
	return stage


func _perform(stage: CutsceneStage) -> void:
	# Die Welt darunter ist verdeckt und muss nicht gezeichnet werden.
	_host = get_viewport()
	_host_3d_off = _host.disable_3d
	_host.disable_3d = true
	_picture.modulate.a = 1.0
	_cover.modulate.a = 0.0
	stage.flow.animation_finished.connect(func(_name: StringName) -> void: _ended.emit())
	stage.flow.play(CutsceneStage.CLIP)
	started.emit()
	_allow_skip()
	await _ended
	_skippable = false
	_hint.hide()
	await _fade(1.0)
	_picture.hide()
	stage.queue_free()
	_restore_host()


func _restore_host() -> void:
	if is_instance_valid(_host):
		_host.disable_3d = _host_3d_off
	_host = null


func _exit_tree() -> void:
	_restore_host()
	if _holds_music:
		_hold_music(false)


func _hold_music(on: bool) -> void:
	_holds_music = on
	Music.held = on


## Zeichnet jede Einstellung einmal, stumm, damit im Ablauf nichts mehr lädt; beim ersten Mal
## (`first`) kommt das Bild Sorte für Sorte (ShaderSteps).
func _warm_up(stage: CutsceneStage, first: bool, tell: Callable) -> void:
	var cuts := stage.cut_times()
	for c in cuts.size():
		stage.flow.play(CutsceneStage.CLIP)
		stage.flow.seek(cuts[c], true, true)
		stage.flow.pause()
		if first and c == 0:
			await ShaderSteps.reveal(stage, func(k: float) -> void:
				tell.call(lerpf(LOAD_SHARE, DRAW_SHARE, k)))
		for i in WARM_FRAMES:
			await get_tree().process_frame
		tell.call(lerpf(DRAW_SHARE, 1.0, float(c + 1) / cuts.size()))
	stage.flow.stop()


func _allow_skip() -> void:
	await get_tree().create_timer(SKIP_GRACE_S, true, false, true).timeout
	_skippable = true
	_hint.show()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventMouseButton
			or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if _skippable and event.is_pressed() and not event.is_echo() and _skips(event):
		_skippable = false
		_ended.emit()


static func _skips(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	return event is InputEventJoypadButton or event.is_action("ui_accept") \
			or event.is_action("ui_cancel")


func _load(path: String, tell: Callable) -> PackedScene:
	if not ResourceLoader.exists(path) or ResourceLoader.load_threaded_request(path) != OK:
		return null
	var progress := []
	while ResourceLoader.load_threaded_get_status(path, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		tell.call(float(progress[0]))
		await get_tree().process_frame
	tell.call(1.0)
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	_prepared[path] = scene
	return scene


func _fade(alpha: float) -> void:
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(_cover, "modulate:a", alpha, FADE_S)
	await tween.finished
