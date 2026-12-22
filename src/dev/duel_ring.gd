extends Control
## Zeitring der Duell-Werkbank: der Rest der Antwortzeit, im Uhrzeigersinn ab oben.

## Strichbreite in px.
const WIDTH := 6.0
const BACK := Color(0.0, 0.0, 0.0, 0.45)
const FULL := Color(1.0, 0.85, 0.35)
const LATE := Color(0.95, 0.25, 0.2)
## Unter diesem Rest (Anteil) wird der Ring rot.
const LATE_RATIO := 0.3

var ratio := 1.0:
	set(value):
		ratio = clampf(value, 0.0, 1.0)
		queue_redraw()


func _draw() -> void:
	var radius := minf(size.x, size.y) * 0.5 - WIDTH
	draw_arc(size / 2.0, radius, 0.0, TAU, 48, BACK, WIDTH, true)
	if ratio > 0.0:
		draw_arc(size / 2.0, radius, -PI / 2.0, -PI / 2.0 + TAU * ratio, 48,
				LATE if ratio < LATE_RATIO else FULL, WIDTH, true)
