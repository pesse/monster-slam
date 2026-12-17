class_name DifficultyChoice
extends VBoxContainer
## Die Schwierigkeit der nächsten Welle (1..5), ein Beitrag des Wellenkampfs zum Platz vor
## der nächsten Welle im Abschluss (`WaveStats.set_choice`, ADR 0040 Punkt 3).
## Die Knöpfe haben `FOCUS_NONE`, sonst holt das Antwortfeld den Klick.

## Index in ChoiceRow; die Knöpfe stehen für die Stufen 1..5.
var _selected := 2

@onready var _buttons: Array = %ChoiceRow.get_children()


func _ready() -> void:
	for i in _buttons.size():
		(_buttons[i] as Button).pressed.connect(_on_pressed.bind(i))
	_highlight()


## Die gewählte Stufe (1..5).
func level() -> int:
	return _selected + 1


## Wählt `level` (1..5) vor, z. B. die Stufe der eben gespielten Welle.
func preselect(level_value: int) -> void:
	_selected = clampi(level_value, 1, _buttons.size()) - 1
	_highlight()


func _on_pressed(index: int) -> void:
	_selected = index
	_highlight()


func _highlight() -> void:
	for i in _buttons.size():
		(_buttons[i] as Button).set_pressed_no_signal(i == _selected)
