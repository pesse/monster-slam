class_name ProfileCard
extends Button
## Eine Kachel in „Wer spielt?“: Büste, Name (dazu der Spielstand-Code) und Level eines
## Profils; gewählt farbig, sonst silbern. „✓ Ausgewählt“ wird nur durchsichtig, damit die Höhe bleibt.

## Höhe der Büste (px), wenn unter dem Namen noch der Code steht.
const BUST_HEIGHT_WITH_CODE := 72.0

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
	var code := SaveCode.pretty(SaveCode.of_profile(id))
	var named := not UserSettings.own_name(id).is_empty()
	# Ein Spielstand-Code (ADR 0036) ist länger als die meisten Namen und muss ganz lesbar sein.
	if not code.is_empty() and not named:
		name_label.theme_type_variation = &"IntroCardCode"
	var code_label := get_node("%CodeLabel") as Label
	code_label.text = code
	code_label.visible = named and not code.is_empty()
	if code_label.visible:
		(get_node("%Bust") as Control).custom_minimum_size.y = BUST_HEIGHT_WITH_CODE
	(get_node("%LevelLabel") as Label).text = "Level %d" % level


func _show_selected(on: bool) -> void:
	_bust.material = null if on else _silver
	(%Selected as Label).modulate.a = 1.0 if on else 0.0
