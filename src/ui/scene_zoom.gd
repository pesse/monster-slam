class_name SceneZoom
extends CanvasLayer
## Zoom zwischen Karte und Kampf (ADR 0006) für Szenen, die keine MapCanvas sind. Ein
## Schleier blendet aus (`reveal`) oder ein (`cover`); die Bewegung darunter macht die Szene
## selbst über `apply(k)`, k von 0 bis 1. Gerechnet nach der Wanduhr mit gedeckeltem Schritt,
## unabhängig von `Engine.time_scale` und langen ersten Frames.

signal finished

## Maßstab der Welt am Anfang von `reveal` und am Ende von `cover`.
const FROM := 0.8

@onready var _veil: ColorRect = $Veil
## Balken und Sprüche hinter dem geschlossenen Schleier (FightFrame.open).
@onready var loading: WarmupProgress = $Veil/Loading
var _apply := Callable()
var _t := -1.0
var _ease_in := false
var _last_usec := 0
## Dauer des laufenden Übergangs (s); der Schleier braucht davon nur die ersten
## MapCanvas.ZOOM_FROM_TIME.
var _seconds := MapCanvas.ZOOM_FROM_TIME


func _ready() -> void:
	set_process(false)


## Kommt aus dem Dunkel: der Schleier geht, `apply` bekommt k = 0 → 1 (langsamer werdend),
## zuletzt genau 1. `seconds` > 0: so lange dauert die Bewegung, etwa eine Kamerafahrt; der
## Schleier geht trotzdem in MapCanvas.ZOOM_FROM_TIME.
func reveal(apply: Callable = Callable(), seconds := 0.0) -> void:
	_start(apply, false, seconds)


## Springt ans Ende eines laufenden Übergangs.
func skip() -> void:
	if _t >= 0.0:
		_t = 1.0
		advance(0.0)


## Hält den Schleier geschlossen, bis `reveal` kommt (z. B. für FxWarmup).
func hold() -> void:
	_veil.modulate.a = 1.0


## Geht ins Dunkel: der Schleier kommt, `apply` bekommt k = 0 → 1 (schneller werdend).
## Danach kommt `finished` — dann wechselt die Szene.
func cover(apply: Callable = Callable()) -> void:
	loading.modulate.a = 0.0
	_start(apply, true, 0.0)


func is_running() -> bool:
	return _t >= 0.0


func _start(apply: Callable, ease_in: bool, seconds: float) -> void:
	_apply = apply
	_ease_in = ease_in
	_seconds = seconds if seconds > 0.0 else MapCanvas.ZOOM_FROM_TIME
	_t = 0.0
	_last_usec = Time.get_ticks_usec()
	_show(0.0)
	set_process(true)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var step := (now - _last_usec) / 1000000.0
	_last_usec = now
	advance(step)


## Einen Schritt weiter, `step` in Sekunden, höchstens MapCanvas.MAX_ZOOM_STEP.
func advance(step: float) -> void:
	if _t < 0.0:
		return
	_t = minf(1.0, _t + minf(step, MapCanvas.MAX_ZOOM_STEP) / _seconds)
	_show(_t)
	if _t >= 1.0:
		_t = -1.0
		set_process(false)
		finished.emit()


func _show(t: float) -> void:
	var k := t * t * t if _ease_in else 1.0 - pow(1.0 - t, 3.0)
	var veil_t := minf(1.0, t * _seconds / MapCanvas.ZOOM_FROM_TIME)
	var veil_k := veil_t * veil_t * veil_t if _ease_in else 1.0 - pow(1.0 - veil_t, 3.0)
	_veil.modulate.a = veil_k if _ease_in else 1.0 - veil_k
	if _apply.is_valid():
		_apply.call(k)
