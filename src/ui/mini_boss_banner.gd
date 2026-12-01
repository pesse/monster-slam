class_name MiniBossBanner
extends Control
## Die Ankündigung des Mini-Bosses (ADR 0034): Wappen und Band oben über dem Feld, solange
## er sich ankündigt. Läuft in Spielzeit wie MiniBoss.ANNOUNCE_LEAD und hält mit der Pause an.

## Dauern (s): Wappen schlägt ein, Band blendet auf, Ausblenden am Ende.
const SLAM := 0.35
const UNFOLD := 0.25
const FADE := 0.4
## Pochen des Wappens: Ausschlag (Anteil der Größe) und Dauer eines Schlags (s).
const PULSE := 0.08
const BEAT := 0.45
const RISE := 24.0
const INK := Color(1.0, 0.86, 0.35)

@onready var _box: Control = %Box
@onready var _emblem: Control = %Emblem
@onready var _plate: Control = %Plate
@onready var _text: Label = %Text

var _tween: Tween
var _beat: Tween
var _rest_y := 0.0


func _ready() -> void:
	_rest_y = _box.position.y
	_text.self_modulate = INK


## Steht `seconds` lang, Ausblenden eingeschlossen.
func play(seconds: float) -> void:
	_stop()
	visible = true
	_box.position.y = _rest_y
	_box.modulate = Color.WHITE
	_emblem.pivot_offset = _emblem.size / 2.0
	_emblem.scale = Vector2.ONE * 2.4
	_emblem.modulate = Color(2.0, 2.0, 2.0, 0.0)
	_plate.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_emblem, "scale", Vector2.ONE, SLAM).set_trans(Tween.TRANS_BACK) \
			.set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_emblem, "modulate", Color.WHITE, SLAM)
	_tween.tween_property(_plate, "modulate:a", 1.0, UNFOLD)
	_tween.tween_callback(_pulse)
	_tween.tween_interval(maxf(0.0, seconds - SLAM - UNFOLD - FADE))
	_tween.tween_property(_box, "modulate:a", 0.0, FADE)
	_tween.parallel().tween_property(_box, "position:y", _rest_y - RISE, FADE)
	_tween.tween_callback(_stop)


func _pulse() -> void:
	_beat = create_tween().set_loops()
	_beat.tween_property(_emblem, "scale", Vector2.ONE * (1.0 + PULSE), BEAT / 2.0) \
			.set_trans(Tween.TRANS_SINE)
	_beat.tween_property(_emblem, "scale", Vector2.ONE, BEAT / 2.0).set_trans(Tween.TRANS_SINE)


func _stop() -> void:
	for t: Tween in [_tween, _beat]:
		if t != null and t.is_valid():
			t.kill()
	visible = false
