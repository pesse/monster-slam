class_name SettingsLink
extends Button
## Das Zahnrad, das die Einstellungen über dem Screen öffnet (SettingsOverlay), wie F10.

## Aus im Kampf: dort gibt es keine Hinweise.
@export var hinted := true


func _ready() -> void:
	pressed.connect(SettingsOverlay.open)
	if hinted:
		Hints.attach(self, "Einstellungen", "", "F10")
