class_name FightFrame
extends Node
## Was jeder Kampf um sich hat (ADR 0040, Punkt 10): Start hinter dem Schleier, Pause,
## Einstellungen, Rückfrage und Verlassen. Gerüst (`Fight`) und Bosse melden sich mit `bind`
## an; was Esc heißt, entscheidet der Kampf (`leave_requested`). Pausenbild, Rückfrage,
## Schleier und Pausenknopf liegen in seiner Szene, an der Stelle, die er für sie hat.

## Esc, auch in der Pause, solange keine Rückfrage offen ist. Der Kampf fragt (`ask`) oder
## geht (`leave`).
signal leave_requested
## „Rasten“ in der Pause; nur, wenn `may_rest` beim Pausieren true gab.
signal rest_requested
## Die Rückfrage aus `ask` ist bestätigt; der Baum läuft wieder, die Uhr steht noch.
signal confirmed
## Der Kampf geht, gleich vor dem Schleier: was noch läuft, soll aufhören.
signal leaving

## So viele Bildwechsel wartet der Ladebalken ohne 3D; der erste fällt noch in das Bild, in dem
## der Kampf aufgebaut wird.
const LOADING_FRAMES := 2
## Anteil des Ladebalkens für die Landschaft; den Rest füllt das Vorwärmen des Kampfs.
const LANDSCAPE_SHARE := 0.4

@export var pause_overlay: PauseOverlay
@export var confirm: ConfirmDialog
@export var scene_zoom: SceneZoom
## Der Knopf, der pausiert; ohne geht es nur mit der Taste.
@export var pause_button: Button

## Werkbank: statt Schleier und Szenenwechsel beim Verlassen. Vor `leave` setzen.
var on_leave := Callable()
## Ob die Pause „Rasten“ anbietet (-> bool); leer: nie. Gefragt beim Pausieren.
var may_rest := Callable()
## Dauer (s) der Bewegung nach dem Vorwärmen, etwa einer Kamerafahrt; 0: der übliche Zoom.
## Vor `open` setzen. Jede Taste und jeder Klick springt ans Ende.
var intro_time := 0.0

var _clock: BattleClock
var _is_busy := Callable()
var _is_typing := Callable()
var _set_input := Callable()
var _zoom := Callable()
## Darf pausiert werden (beim Gerüst: in einer Welle)?
var _active := false
var _paused := false
## Hat die Rückfrage den Baum angehalten? Dann gibt ihr Ende ihn wieder frei.
var _dialog_paused := false
var _warming := false
var _leaving := false
## Läuft die Bewegung aus `open` noch (überspringbar)?
var _intro := false


func _ready() -> void:
	pause_overlay.toggle_requested.connect(_on_pause_key)
	pause_overlay.leave_requested.connect(_request_leave)
	pause_overlay.resume_requested.connect(_on_resume_button)
	pause_overlay.rest_requested.connect(_on_rest_button)
	confirm.confirmed.connect(_on_confirmed)
	confirm.cancelled.connect(_on_cancelled)
	if pause_button != null:
		pause_button.pressed.connect(toggle_pause)
		pause_button.disabled = true


## Meldet den Kampf an. `host` ist der Screen für die Einstellungen (ADR 0039), `clock` misst
## seine Kampfzeit. Was der Kampf meldet: `is_busy` () -> bool (keine Pause, keine
## Einstellungen), `is_typing` () -> bool (ein bares P ist ein Buchstabe). `set_input`
## (on: bool) schaltet seine Eingabe, leer, wo der angehaltene Baum genügt; `zoom`
## (Maßstab: float) zeigt die Welt beim Ein- und Auszoomen.
func bind(host: Node, clock: BattleClock, is_busy: Callable, is_typing: Callable,
		set_input: Callable, zoom: Callable) -> void:
	_clock = clock
	_is_busy = is_busy
	_is_typing = is_typing
	_set_input = set_input
	_zoom = zoom
	SettingsOverlay.attach(host, may_open_settings, true)


## Hinter dem geschlossenen Schleier vorwärmen (FxWarmup), dann einzoomen. `warm` darf
## warten. Die Uhr steht so lange.
func open(warm: Callable) -> void:
	_clock.hold(true)
	scene_zoom.hold()
	_warming = true
	scene_zoom.loading.start()
	await _show_loading()
	if not is_inside_tree():
		_warming = false
		return
	FxWarmup.span = Vector2(0.0, 1.0)
	FxWarmup.progress = _on_warm_progress
	AchievementToast.warm_up(FxWarmup.GLYPHS)
	await warm.call()
	AchievementToast.cool_down()
	FxWarmup.progress = Callable()
	_warming = false
	if not is_inside_tree():
		return
	scene_zoom.loading.finish()
	_intro = intro_time > 0.0
	scene_zoom.reveal(func(k: float) -> void: _zoom.call(lerpf(SceneZoom.FROM, 1.0, k)),
			intro_time)
	if _intro:
		await scene_zoom.finished
		_intro = false
		if _leaving or not is_inside_tree():
			return
	_clock.hold(false)


func _on_warm_progress(k: float) -> void:
	scene_zoom.loading.set_progress(lerpf(LANDSCAPE_SHARE, 1.0, k))


## Zeichnet Schleier und Ladebalken ohne 3D (LOADING_FRAMES), dann die Landschaft in Schritten
## (ShaderSteps).
func _show_loading() -> void:
	var viewport := get_viewport()
	var tree := get_tree()
	viewport.disable_3d = true
	for i in LOADING_FRAMES:
		await tree.process_frame
	if is_instance_valid(viewport):
		viewport.disable_3d = false
	if not is_inside_tree():
		return
	await ShaderSteps.reveal(owner if owner != null else get_parent(), func(k: float) -> void:
		if is_instance_valid(scene_zoom):
			scene_zoom.loading.set_progress(k * LANDSCAPE_SHARE))


## Ab jetzt darf pausiert werden, oder nicht mehr; eine laufende Pause und eine offene
## Rückfrage enden damit.
func set_active(on: bool) -> void:
	_active = on
	if pause_button != null:
		pause_button.disabled = not on or _leaving
	if on:
		return
	if _paused:
		toggle_pause()
	if confirm.visible:
		confirm.hide()
		_release_dialog()
		_clock.hold(false)


# --- Pause -----------------------------------------------------------------------------

## Pausiert oder setzt fort; false, wenn gerade keine Pause möglich ist (nicht aktiv, in
## Überblendungen, wenn der Baum schon steht oder der Kampf beschäftigt ist). `note` steht in
## der Pause über den Tasten.
func toggle_pause(note := "") -> bool:
	if _paused:
		_paused = false
		pause_overlay.hide_pause()
		get_tree().paused = false
		if not confirm.visible:
			_input_on(true)
		return true
	if not _active or _warming or _leaving or scene_zoom.is_running() or get_tree().paused \
			or _is_busy.call():
		return false
	_paused = true
	get_tree().paused = true
	_input_on(false)
	pause_overlay.show_pause(note, may_rest.is_valid() and bool(may_rest.call()))
	return true


func is_paused() -> bool:
	return _paused


## Strg+P immer, das bare P nur, solange nicht getippt wird; in der Pause ist die Eingabe
## weg, dort setzt es immer fort.
func _on_pause_key(bare: bool) -> void:
	if confirm.visible or (bare and not _paused and _is_typing.call()):
		return
	if toggle_pause():
		pause_overlay.consume()


func _on_rest_button() -> void:
	if _paused and not confirm.visible:
		rest_requested.emit()


func _on_resume_button() -> void:
	if _paused and not confirm.visible:
		toggle_pause()


## Nicht in Überblendungen und nicht, solange der Kampf beschäftigt ist.
func may_open_settings() -> bool:
	return not (_warming or _leaving or scene_zoom.is_running() or _is_busy.call())


# --- Rückfrage und Verlassen ---------------------------------------------------------

## Esc außerhalb der Pause; in der Pause meldet `PauseOverlay.leave_requested`. Während der
## Bewegung aus `open` springt jede Taste und jeder Klick nur ans Ende.
func _input(event: InputEvent) -> void:
	if _intro:
		if event.is_pressed() and not event.is_echo() and (event is InputEventKey
				or event is InputEventMouseButton or event is InputEventJoypadButton):
			get_viewport().set_input_as_handled()
			scene_zoom.skip()
		return
	if not event.is_action_pressed("ui_cancel") or confirm.visible:
		return
	get_viewport().set_input_as_handled()
	_request_leave()


func _request_leave() -> void:
	if not (_warming or _leaving or confirm.visible):
		leave_requested.emit()


## Stellt die Rückfrage; sie hält Uhr, Eingabe und Baum an. Bestätigt kommt `confirmed`,
## sonst geht es weiter wie vorher.
func ask(title: String, body: String, action: String, keep: String) -> void:
	if _warming or _leaving or confirm.visible:
		return
	_clock.hold(true)
	_input_on(false)
	_dialog_paused = not get_tree().paused
	if _dialog_paused:
		get_tree().paused = true
	confirm.ask(title, body, action, keep)


func is_asking() -> bool:
	return confirm.visible


func _release_dialog() -> void:
	if _dialog_paused:
		_dialog_paused = false
		get_tree().paused = false


func _on_confirmed() -> void:
	_release_dialog()
	confirmed.emit()


func _on_cancelled() -> void:
	_release_dialog()
	_clock.hold(false)
	if _active and not _paused:
		_input_on(true)


## Geht hinaus: Pause zu, Uhr gestoppt, `leaving`, dann der Schleier und der Rückweg
## (RunRequest.return_scene). Nicht in Überblendungen und nur einmal.
func leave() -> void:
	if scene_zoom.is_running() or _warming or _leaving:
		return
	# Der Zoom hinaus braucht den laufenden Baum.
	if _paused:
		toggle_pause()
	_leaving = true
	if pause_button != null:
		pause_button.disabled = true
	_clock.stop()
	_input_on(false)
	leaving.emit()
	if on_leave.is_valid():
		on_leave.call()
		return
	MapSelection.zoom_out = RunRequest.is_level()
	scene_zoom.cover(func(k: float) -> void: _zoom.call(lerpf(1.0, SceneZoom.FROM, k)))
	await scene_zoom.finished
	get_tree().change_scene_to_file(RunRequest.return_scene())


func is_leaving() -> bool:
	return _leaving


func is_warming() -> bool:
	return _warming


func _input_on(on: bool) -> void:
	if _set_input.is_valid():
		_set_input.call(on)
