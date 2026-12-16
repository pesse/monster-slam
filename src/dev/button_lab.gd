extends Control
## Werkbank: die Rahmenknöpfe (FrameButton, FrameButtonGold und was davon erbt) in allen
## Zuständen und in verschiedenen Größen. Der Rahmen muss überall gleich dick sein.
##     GODOT_WINDOW=1 tools/godot.sh res://scenes/dev/button_lab.tscn [-- <Argumente>]
## --shoot: Bild nach reports/buttons/buttons_<breite>x<höhe>.png, dazu --size=1920x1080.
## Ein Knopf mit dem Metadatum `state` zeigt diesen Zustand fest; die übrigen sind echt.

const SHOT_DIR := "res://reports/buttons"
## Wartezeit vor dem Bild, in s.
const SETTLE := 1.0


func _ready() -> void:
	var window_size := _arg("size")
	if not window_size.is_empty():
		var parts := window_size.split("x")
		get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	for button: Button in find_children("*", "Button"):
		if button.has_meta("state"):
			_freeze(button, str(button.get_meta("state")))
	if OS.get_cmdline_user_args().has("--shoot"):
		_shoot.call_deferred()


## Zeigt den Zustand `state` als Ruhezustand. Der Fokus liegt wie in Godot über dem Rahmen.
func _freeze(button: Button, state: String) -> void:
	if state == "focus":
		var ring := Panel.new()
		ring.set_anchors_preset(Control.PRESET_FULL_RECT)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.add_theme_stylebox_override("panel", button.get_theme_stylebox("focus"))
		button.add_child(ring)
	else:
		button.add_theme_stylebox_override("normal", button.get_theme_stylebox(state))
	button.add_theme_color_override("font_color", button.get_theme_color("font_%s_color" % state))


func _shoot() -> void:
	await get_tree().create_timer(SETTLE).timeout
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path(SHOT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var file := "%s/buttons_%dx%d.png" % [dir, img.get_width(), img.get_height()]
	img.save_png(file)
	print("button_lab: ", file)
	get_tree().quit()


func _arg(arg_name: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % arg_name):
			return a.get_slice("=", 1)
	return ""
