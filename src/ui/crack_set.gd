@tool
class_name CrackSet
extends Resource
## Rissmotive in einem Atlas, die `FrameStyle` über die Steinfläche legt.
## Erzeugt von `src/dev/button_frames.gd`.

enum Kind {
	## Liegt ganz in der Fläche, alle Enden laufen aus.
	FREE,
	## Sitzt an der Oberkante, gespiegelt an der Unterkante.
	EDGE,
	## Läuft von Kante zu Kante und muss die Fläche in der Höhe füllen.
	THROUGH,
}

@export var texture: Texture2D
@export var regions: Array[Rect2] = []
## `Kind` je Eintrag in `regions`.
@export var kinds := PackedInt32Array()
