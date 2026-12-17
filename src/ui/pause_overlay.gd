class_name PauseOverlay
extends Control
## Die Pause des Wellenkampfs: erkennt Strg+P bzw. P und zeigt das abgedunkelte Bild (keine
## Bedenkzeit). Ob pausiert werden darf, entscheidet der Aufrufer. Läuft mit process_mode
## ALWAYS, damit die Taste auch im angehaltenen Baum ankommt.

## Strg+P oder (wo erlaubt) P. `bare`: ohne Strg gedrückt.
signal toggle_requested(bare: bool)
## Esc in der Pause: der Kampf soll enden wie mit Esc im laufenden Kampf.
signal leave_requested
## Der Knopf „Weiter": die Pause soll enden.
signal resume_requested
## Der Knopf „Rasten": der Lauf soll mitten in der Welle rasten (ADR 0020).
signal rest_requested

## In der Pause ist die Eingabe weg, das nackte P beendet sie also immer.
const KEYS := "P: weiter · F10: Einstellungen · Esc: Kampf beenden"

@onready var _dim: ColorRect = %Dim
@onready var _keys: Label = %Keys
@onready var _note: Label = %Note


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	(%SettingsButton as Button).pressed.connect(SettingsOverlay.open)
	(%ResumeButton as Button).pressed.connect(resume_requested.emit)
	(%RestButton as Button).pressed.connect(rest_requested.emit)


func is_shown() -> bool:
	return _dim.visible


## `note`: ein Satz über den Tasten, warum pausiert ist; leer ohne. `rests`: mit „Rasten“.
func show_pause(note := "", rests := false) -> void:
	(%RestButton as Button).visible = rests
	_note.text = note
	_note.visible = not note.is_empty()
	_keys.text = KEYS
	_dim.visible = true


func hide_pause() -> void:
	_dim.visible = false


## `_input`, weil die Antwortzeile den Fokus hält und ein „p" sonst als Buchstabe ankäme.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_P and not key.alt_pressed and not key.shift_pressed:
		toggle_requested.emit(not key.ctrl_pressed)
	elif is_shown() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave_requested.emit()


## Für den Aufrufer: die Taste ist verbraucht (der Buchstabe soll nicht ins Feld).
func consume() -> void:
	get_viewport().set_input_as_handled()
