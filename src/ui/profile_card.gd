class_name ProfileCard
extends Button
## Eine Kachel in „Wer spielt?“: Büste, Name und Level eines Profils; gewählt farbig,
## sonst silbern. „✓ Ausgewählt“ wird nur durchsichtig, damit die Höhe bleibt.

var profile_id := ""

@onready var _bust: TextureRect = %Bust
@onready var _silver: Material = _bust.material


func _ready() -> void:
	toggled.connect(_show_selected)
	_show_selected(button_pressed)


## Vor dem Einhängen aufrufen; `level` kommt von PlayerLevel.level_of.
func setup(id: String, level: int) -> void:
	profile_id = id
	var name_label := get_node("%NameLabel") as Label
	name_label.text = UserSettings.display_name(id)
	# Ein Spielstand-Code (ADR 0036) ist länger als die meisten Namen und muss ganz lesbar sein.
	if not SaveCode.of_profile(id).is_empty():
		name_label.theme_type_variation = &"IntroCardCode"
	(get_node("%LevelLabel") as Label).text = "Level %d" % level


func _show_selected(on: bool) -> void:
	_bust.material = null if on else _silver
	(%Selected as Label).modulate.a = 1.0 if on else 0.0
