class_name CheckMenu
extends MenuButton
## Dropdown mit Häkchen für mehrere Werte; keine Wahl heißt „keine Einschränkung“. Das Menü
## bleibt beim Anklicken offen. Die Beschriftung nennt die Wahl („Unit 1 +2“), ohne Wahl `label`.

signal changed()

## Name des Filters, steht ohne Wahl auf dem Knopf.
@export var label := ""
## Steht, wenn gesetzt, auf dem Knopf, solange alles oder nichts gewählt ist.
@export var all_label := ""

## [{ text, value }] in Anzeigereihenfolge; { heading } ist eine Zwischenüberschrift. Ein
## Eintrag mit `alone: true` steht nur allein: ihn zu wählen nimmt die anderen heraus.
var _options: Array = []
var _checked: Dictionary = {}
## Gesperrte Werte (disable_values): sie bleiben gewählt, lassen sich aber nicht umschalten.
var _disabled: Dictionary = {}


func _ready() -> void:
	var popup := get_popup()
	popup.hide_on_checkable_item_selection = false
	popup.id_pressed.connect(_on_id_pressed)
	_render()


## Setzt die Einträge neu. Gewählte Werte, die es weiter gibt, bleiben gewählt.
func set_options(options: Array) -> void:
	_options = options.duplicate()
	var still := {}
	for option in _choices():
		if _checked.has(option["value"]):
			still[option["value"]] = true
	_checked = still
	_disabled.clear()
	var popup := get_popup()
	popup.clear()
	for i in _options.size():
		if _options[i].has("heading"):
			popup.add_separator(str(_options[i]["heading"]))
			continue
		popup.add_check_item(str(_options[i]["text"]), i)
		popup.set_item_checked(popup.get_item_index(i), _checked.has(_options[i]["value"]))
	disabled = _choices().is_empty()
	_render()


## Die gewählten Werte, leer ohne Wahl.
func values() -> Array:
	return _choices().map(func(o): return o["value"]).filter(func(v): return _checked.has(v))


## Sperrt genau die Einträge mit einem Wert aus `values`.
func disable_values(values: Array) -> void:
	_disabled.clear()
	for v in values:
		_disabled[v] = true
	for i in _options.size():
		if not _options[i].has("heading"):
			get_popup().set_item_disabled(get_popup().get_item_index(i),
					_disabled.has(_options[i]["value"]))


func is_value_disabled(value: Variant) -> bool:
	return _disabled.has(value)


## Wählt genau `chosen`, ohne `changed` zu senden.
func set_values(chosen: Array) -> void:
	_checked.clear()
	for i in _options.size():
		if _options[i].has("heading"):
			continue
		var on: bool = _options[i]["value"] in chosen
		if on:
			_checked[_options[i]["value"]] = true
		get_popup().set_item_checked(get_popup().get_item_index(i), on)
	_render()


func clear_checks() -> void:
	_checked.clear()
	for i in get_popup().item_count:
		if get_popup().is_item_checkable(i):
			get_popup().set_item_checked(i, false)
	_render()
	changed.emit()


func _on_id_pressed(id: int) -> void:
	var value: Variant = _options[id]["value"]
	if _checked.has(value):
		_checked.erase(value)
	else:
		var alone := bool(_options[id].get("alone", false))
		for option in _choices():
			if alone or bool(option.get("alone", false)):
				_checked.erase(option["value"])
		_checked[value] = true
	for i in _options.size():
		if not _options[i].has("heading"):
			get_popup().set_item_checked(get_popup().get_item_index(i),
					_checked.has(_options[i]["value"]))
	_render()
	changed.emit()


func _render() -> void:
	var chosen := _choices().filter(func(o): return _checked.has(o["value"]))
	if not all_label.is_empty() and (chosen.is_empty() or chosen.size() == _choices().size()):
		text = all_label + " ▾"
	elif chosen.is_empty():
		text = label + " ▾"
	elif chosen.size() == 1:
		text = str(chosen[0]["text"]) + " ▾"
	else:
		text = "%s +%d ▾" % [chosen[0]["text"], chosen.size() - 1]


## Die wählbaren Einträge, ohne Zwischenüberschriften.
func _choices() -> Array:
	return _options.filter(func(o): return not o.has("heading"))
