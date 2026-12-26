extends Node
## Werkbank: Cutscenes abspielen, anhalten und durchfahren (scenes/dev/cutscene_lab.tscn).
## Den Ablauf selbst bearbeitet man im Editor: scenes/cutscenes/<Name>.tscn öffnen,
## Knoten „Ablauf“ wählen.
##     GODOT_WINDOW=1 tools/godot.sh res://scenes/dev/cutscene_lab.tscn
##         Leertaste hält an, R von vorn, Enter überspringt, K wechselt die Kulisse,
##         H blendet die Leiste aus, Escape beendet. Jede Taste hat auch einen Knopf.
##     … -- --scene=<Name>     Cutscene, ohne Angabe plan; auch mit --shoot und --movie
##     … -- --set=<Thema>       Kulisse, z. B. spring_grove; auch mit --shoot und --movie
##     … -- --shoot[=<s>,<s>…]   Bilder dieser Zeitpunkte nach reports/cutscenes/, dann Ende
##     … --write-movie <datei.avi> --fixed-fps 30 res://… -- --movie   Film mit Ton, dann Ende

const SET_DIR := "res://scenes/cutscenes/sets"
const SHOT_DIR := "res://reports/cutscenes"
## Abstand (s) der Bilder von --shoot ohne Zeiten.
const SHOT_STEP := 0.6
## Bilder, die nach einem Sprung vergehen, bis Skelette und Kamera stehen.
const SETTLE_FRAMES := 3

@onready var _stage: CutsceneStage = %Cutscene
@onready var _flow: AnimationPlayer = _stage.flow
@onready var _panel: Control = %Panel
@onready var _play: Button = %PlayButton
@onready var _time: HSlider = %TimeSlider
@onready var _readout: Label = %Readout

var _clip: StringName
var _sets: Array[String] = []
var _set := 0
var _scene := "plan"


func _ready() -> void:
	_pick_scene()
	_clip = _flow.get_animation_list()[0]
	_time.max_value = _length()
	_time.value_changed.connect(_scrub)
	_play.pressed.connect(_toggle)
	(%RestartButton as Button).pressed.connect(_restart)
	(%SkipButton as Button).pressed.connect(_skip)
	(%SetButton as Button).pressed.connect(_next_set)
	(%HideButton as Button).pressed.connect(func() -> void: _panel.hide())
	(%QuitButton as Button).pressed.connect(func() -> void: get_tree().quit())
	_find_sets()
	var times := _shot_times()
	if times.is_empty():
		if OS.get_cmdline_user_args().has("--movie"):
			_panel.hide()
			_flow.animation_finished.connect(func(_name: StringName) -> void: get_tree().quit())
		_restart()
	else:
		_shoot.call_deferred(times)


func _process(_delta: float) -> void:
	_play.text = "Anhalten (Leertaste)" if _flow.is_playing() else "Abspielen (Leertaste)"
	if _flow.is_playing():
		_time.set_value_no_signal(_flow.current_animation_position)
	_readout.text = "%.2f / %.1f s" % [_time.value, _length()]


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_SPACE:
			_toggle()
		KEY_R:
			_restart()
		KEY_ENTER, KEY_KP_ENTER:
			_skip()
		KEY_K:
			_next_set()
		KEY_H:
			_panel.visible = not _panel.visible
		KEY_ESCAPE:
			get_tree().quit()
		_:
			return
	get_viewport().set_input_as_handled()


## Tauscht die Cutscene gegen die aus --scene.
func _pick_scene() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			_scene = arg.trim_prefix("--scene=")
	if _scene == "plan":
		return
	var packed := load(UnitCutscene.scene_path(_scene)) as PackedScene
	if packed == null:
		push_error("Cutscene „%s“ fehlt" % _scene)
		return
	_stage.free()
	_stage = packed.instantiate()
	add_child(_stage)
	_flow = _stage.flow


func _find_sets() -> void:
	for file in ResourceLoader.list_directory(SET_DIR):
		if file.ends_with(".tscn"):
			_sets.append(file.get_basename())
	var wanted := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--set="):
			wanted = arg.trim_prefix("--set=")
			if not _sets.has(wanted):
				push_error("Kulisse „%s“ fehlt, vorhanden: %s" % [wanted, ", ".join(_sets)])
	var current := (_stage.scenery as PackedScene).resource_path.get_file().get_basename()
	_set = maxi(_sets.find(current), 0)
	if _sets.has(wanted):
		_show_set(_sets.find(wanted))


func _next_set() -> void:
	_show_set((_set + 1) % _sets.size())


func _show_set(index: int) -> void:
	_set = index
	_stage.scenery = load("%s/%s.tscn" % [SET_DIR, _sets[index]])


func _length() -> float:
	return _flow.get_animation(_clip).length


func _toggle() -> void:
	if _flow.is_playing():
		_flow.pause()
	elif _time.value >= _length():
		_restart()
	else:
		_flow.play(_clip)


func _restart() -> void:
	_flow.stop()
	_flow.play(_clip)


## Überspringen endet im selben Bild wie Zuschauen.
func _skip() -> void:
	_time.value = _length()


func _scrub(seconds: float) -> void:
	_flow.play(_clip)
	_flow.seek(seconds, true)
	_flow.pause()


## Die Zeitpunkte aus --shoot; leer: die Werkbank läuft normal.
func _shot_times() -> Array[float]:
	var out: Array[float] = []
	var step := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg == "--shoot":
			step = SHOT_STEP
		elif arg.begins_with("--shoot="):
			for part in arg.trim_prefix("--shoot=").split(",", false):
				out.append(float(part))
	if step > 0.0:
		for i in int(_length() / step) + 1:
			out.append(i * step)
	return out


func _shoot(times: Array[float]) -> void:
	_panel.hide()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	for i in times.size():
		_scrub(times[i])
		for k in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s_%s_%03d_%05.2fs.png" % [SHOT_DIR, _scene, _sets[_set], i, times[i]]
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	get_tree().quit()
