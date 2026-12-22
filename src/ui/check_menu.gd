class_name CheckMenu
extends MenuButton
## Dropdown mit Häkchen für mehrere Werte; keine Wahl heißt „keine Einschränkung“. Das Menü
## bleibt beim Anklicken offen. Die Beschriftung nennt die Wahl („Unit 1 +2“), ohne Wahl `label`.

signal changed()

## Name des Filters, steht ohne Wahl auf dem Knopf.
@export var label := ""
## Steht, wenn gesetzt, auf dem Knopf, solange alles oder nichts gewählt ist.
@export var all_label := ""

## [{ text, value }] in Anzeigereihenfolge. { heading: "Name" } öffnet ein Untermenü mit den
## Einträgen bis zur nächsten Überschrift, { heading: "" } ist ein Trennstrich. Ein Eintrag
## mit `alone: true` steht nur allein: ihn zu wählen nimmt die anderen heraus. Ein Eintrag mit
## `switch: true` ist ein Schalter für sich: er zählt nicht zur Wahl (values, Beschriftung) und
## steht außerhalb von `alone` (switch_values).
var _options: Array = []
var _checked: Dictionary = {}
## Gesperrte Werte (disable_values): sie bleiben gewählt, lassen sich aber nicht umschalten.
var _disabled: Dictionary = {}
## Index in `_options` -> Popup, in dem der Eintrag steht (das Hauptmenü oder ein Untermenü).
var _popup_of: Dictionary = {}
## Index einer benannten Überschrift -> [Untermenü, Indizes seiner Einträge].
var _groups: Dictionary = {}


func _ready() -> void:
	var popup := get_popup()
	popup.hide_on_checkable_item_selection = false
	popup.id_pressed.connect(_on_id_pressed)
	_render()


## Setzt die Einträge neu. Gewählte Werte, die es weiter gibt, bleiben gewählt.
func set_options(options: Array) -> void:
	_options = options.duplicate()
	var still := {}
	for option in _choices() + _switches():
		if _checked.has(option["value"]):
			still[option["value"]] = true
	_checked = still
	_disabled.clear()
	var popup := get_popup()
	popup.clear(true)
	_popup_of.clear()
	_groups.clear()
	var target := popup
	var group := -1
	for i in _options.size():
		if _options[i].has("heading"):
			var heading := str(_options[i]["heading"])
			target = popup
			group = -1
			if heading.is_empty():
				popup.add_separator()
				continue
			var sub := PopupMenu.new()
			sub.hide_on_checkable_item_selection = false
			sub.id_pressed.connect(_on_id_pressed)
			popup.add_submenu_node_item(heading, sub, i)
			_groups[i] = [sub, []]
			target = sub
			group = i
			continue
		target.add_check_item(str(_options[i]["text"]), i)
		_popup_of[i] = target
		if group >= 0:
			_groups[group][1].append(i)
	disabled = _choices().is_empty() and _switches().is_empty()
	_sync()


## Die gewählten Werte, leer ohne Wahl.
func values() -> Array:
	return _choices().map(func(o): return o["value"]).filter(func(v): return _checked.has(v))


## Die eingeschalteten Schalter.
func switch_values() -> Array:
	return _switches().map(func(o): return o["value"]).filter(func(v): return _checked.has(v))


## Schaltet genau die Schalter aus `on` ein, ohne `changed` zu senden.
func set_switch_values(on: Array) -> void:
	for option in _switches():
		if option["value"] in on:
			_checked[option["value"]] = true
		else:
			_checked.erase(option["value"])
	_sync()


## Sperrt genau die Einträge mit einem Wert aus `values`; ein Untermenü, dessen Einträge
## alle gesperrt sind, auch.
func disable_values(values: Array) -> void:
	_disabled.clear()
	for v in values:
		_disabled[v] = true
	_sync()


func is_value_disabled(value: Variant) -> bool:
	return _disabled.has(value)


func is_value_checked(value: Variant) -> bool:
	return _checked.has(value)


## Wählt genau `chosen`, ohne `changed` zu senden; Schalter bleiben.
func set_values(chosen: Array) -> void:
	for option in _choices():
		if option["value"] in chosen:
			_checked[option["value"]] = true
		else:
			_checked.erase(option["value"])
	_sync()


func clear_checks() -> void:
	for option in _choices():
		_checked.erase(option["value"])
	_sync()
	changed.emit()


func _on_id_pressed(id: int) -> void:
	if _options[id].has("heading"):
		return
	var value: Variant = _options[id]["value"]
	if _checked.has(value):
		_checked.erase(value)
	elif not bool(_options[id].get("switch", false)):
		var alone := bool(_options[id].get("alone", false))
		for option in _choices():
			if alone or bool(option.get("alone", false)):
				_checked.erase(option["value"])
		_checked[value] = true
	else:
		_checked[value] = true
	_sync()
	changed.emit()


## Häkchen und Sperren in die Popups, die Zahl der gewählten Einträge an ihr Untermenü. Ein
## gesperrter Schalter zeigt kein Häkchen und zählt nicht, bleibt aber eingeschaltet.
func _sync() -> void:
	for i in _popup_of:
		var popup: PopupMenu = _popup_of[i]
		var index := popup.get_item_index(i)
		popup.set_item_checked(index, _shows_check(i))
		popup.set_item_disabled(index, _disabled.has(_options[i]["value"]))
	var main := get_popup()
	for i in _groups:
		var members: Array = _groups[i][1]
		var count := members.filter(_shows_check).size()
		var index := main.get_item_index(i)
		var heading := str(_options[i]["heading"])
		main.set_item_text(index, heading if count == 0 else "%s (%d)" % [heading, count])
		main.set_item_disabled(index, members.all(func(m):
				return _disabled.has(_options[m]["value"])))
	_render()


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


func _shows_check(i: int) -> bool:
	var value: Variant = _options[i]["value"]
	return _checked.has(value) \
			and not (bool(_options[i].get("switch", false)) and _disabled.has(value))


## Die wählbaren Einträge, ohne Zwischenüberschriften und Schalter.
func _choices() -> Array:
	return _options.filter(func(o): return not o.has("heading") and not o.get("switch", false))


func _switches() -> Array:
	return _options.filter(func(o): return bool(o.get("switch", false)))
