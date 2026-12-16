extends CanvasLayer
## Die Einstellungen als Overlay über jedem Screen (ADR 0039), mit F10 oder einem
## `SettingsLink`. Ein Screen meldet sich mit `attach` an; hinter dem offenen Fenster
## bekommt er keine Eingaben, in einem Lauf steht dazu der Baum. Das Schließen stellt
## Pause, Maus und Fokus so her, wie sie waren.

signal opened
## `duration_ms`: wie lange das Fenster offen war (Echtzeit), für Bedenkzeiten.
signal closed(duration_ms: int)
## Nach `closed`, wenn im Fenster der Lernstand zurückgesetzt oder ein Spielstand geladen wurde.
signal progress_replaced

## Über Schleier und Plaketten (100), unter Handbuch (110) und Hinweisen (128).
const LAYER := 105
const WINDOW_PATH := "res://scenes/ui/settings_menu.tscn"
const KEY := KEY_F10
## Abfrage und Setter je Weg, auf dem ein Knoten Eingaben bekommt.
const INPUT_WAYS := [
	[&"is_processing_input", &"set_process_input"],
	[&"is_processing_unhandled_input", &"set_process_unhandled_input"],
	[&"is_processing_unhandled_key_input", &"set_process_unhandled_key_input"],
	[&"is_processing_shortcut_input", &"set_process_shortcut_input"],
]

var _screen: Node
var _may_open := Callable()
var _in_run := false
var _window: Control
var _replaced := false
var _opened_at_ms := 0
var _was_paused := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
## Wer den Fokus beim Schließen bekommt, und ob dort gerade geschrieben wurde.
var _focus: Control
var _was_editing := false
## Textfeld, dessen Auswahl den Fokusverlust übersteht, solange das Fenster offen ist.
var _selection_keeper: Control
## Was `_mute` geändert hat: [Objekt, Setter, alter Wert].
var _undo: Array[Array] = []


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


## Meldet `screen` als den an, über dem sich die Einstellungen öffnen, bis er den Baum
## verlässt. `may_open` () -> bool sperrt Augenblicke wie Überblendungen. `in_run`: der Baum
## steht, solange das Fenster offen ist, und der Spielstand darin ist gesperrt.
func attach(screen: Node, may_open := Callable(), in_run := false) -> void:
	_screen = screen
	_may_open = may_open
	_in_run = in_run
	screen.tree_exiting.connect(_on_screen_left.bind(screen), CONNECT_ONE_SHOT)


func is_open() -> bool:
	return _window != null


## Öffnet das Fenster; false, wenn es gerade nicht geht.
func open() -> bool:
	if is_open() or Handbook.is_open() or not is_instance_valid(_screen) \
			or (_may_open.is_valid() and not _may_open.call()):
		return false
	_opened_at_ms = Time.get_ticks_msec()
	_replaced = false
	_was_paused = get_tree().paused
	_mouse_mode = Input.mouse_mode
	_focus = get_viewport().gui_get_focus_owner()
	_was_editing = _focus is LineEdit and (_focus as LineEdit).is_editing()
	if (_focus is LineEdit or _focus is TextEdit) and _focus.deselect_on_focus_loss_enabled:
		_focus.deselect_on_focus_loss_enabled = false
		_selection_keeper = _focus
	_mute(_screen)
	if _in_run:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_window = (load(WINDOW_PATH) as PackedScene).instantiate()
	_window.in_run = _in_run
	_window.closed.connect(close)
	_window.progress_replaced.connect(func() -> void: _replaced = true)
	add_child(_window)
	opened.emit()
	return true


func close() -> void:
	if not is_open():
		return
	_drop_window()
	if _in_run:
		get_tree().paused = _was_paused
	Input.mouse_mode = _mouse_mode
	if is_instance_valid(_focus) and _focus.is_visible_in_tree():
		_focus.grab_focus()
		if _was_editing and _focus is LineEdit:
			(_focus as LineEdit).edit()
	# Erst mit Fokus: ohne ihn löscht das Einschalten die Auswahl.
	if is_instance_valid(_selection_keeper):
		_selection_keeper.deselect_on_focus_loss_enabled = true
	_selection_keeper = null
	_focus = null
	closed.emit(Time.get_ticks_msec() - _opened_at_ms)
	if _replaced:
		progress_replaced.emit()


## Gibt `control` den Fokus; hinter dem offenen Fenster erst beim Schließen.
func give_focus(control: Control) -> void:
	if not is_open():
		control.grab_focus()
		return
	_focus = control
	_was_editing = false


## `_input`, weil ein Textfeld den Fokus haben kann.
func _input(event: InputEvent) -> void:
	if not is_key(event):
		return
	if is_open():
		if Handbook.is_open() or _window.is_asking():
			return
		close()
	elif not open():
		return
	get_viewport().set_input_as_handled()


static func is_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and key.keycode == KEY \
			and not key.ctrl_pressed and not key.alt_pressed and not key.shift_pressed \
			and not key.meta_pressed


## Der Screen geht: ohne ihn gibt es nichts, wohin zurück.
func _on_screen_left(screen: Node) -> void:
	if screen != _screen:
		return
	if is_open():
		_drop_window()
		if _in_run:
			get_tree().paused = false
	_screen = null
	_may_open = Callable()
	_in_run = false
	_focus = null
	_selection_keeper = null


func _drop_window() -> void:
	_window.queue_free()
	_window = null
	for entry in _undo:
		if is_instance_valid(entry[0]):
			entry[0].call(entry[1], entry[2])
	_undo.clear()


## Nimmt `node` und allem darunter Eingaben und Fokus. In einem Lauf hält es auch die
## Oberflächen an, die trotz Baum-Pause liefen; Dienste laufen weiter.
func _mute(node: Node) -> void:
	for way: Array in INPUT_WAYS:
		if node.call(way[0]):
			_change(node, way[1], true, false)
	if _in_run and (node is Control or node is CanvasLayer) \
			and node.process_mode in [Node.PROCESS_MODE_ALWAYS, Node.PROCESS_MODE_WHEN_PAUSED]:
		_change(node, &"set_process_mode", node.process_mode, Node.PROCESS_MODE_DISABLED)
	for child in node.get_children():
		_mute(child)
	# Nach den Kindern: das nimmt den Fokus weg.
	if node is Control and not node.get_parent() is Control:
		_change(node, &"set_focus_behavior_recursive",
				(node as Control).focus_behavior_recursive, Control.FOCUS_BEHAVIOR_DISABLED)


func _change(node: Node, setter: StringName, before: Variant, now: Variant) -> void:
	_undo.append([node, setter, before])
	node.call(setter, now)
