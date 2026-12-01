class_name EndingTable
extends VBoxContainer
## Endungen als Tabelle (ADR 0032): Zeilen sind Zellen, Spalten Klassen, in
## jedem Feld die Endung, gefärbt nach ihrem Stand. Eine Endung, die mehrere Klassen gleich
## bilden, ist eine Lerneinheit und steht mit demselben Stand in jeder ihrer Spalten.

const CELL_SCENE := preload("res://scenes/ui/ending_cell.tscn")
const PROGRESS := preload("res://src/learning/player_progress.gd")

## Breite der Zeilenbeschriftung (px), damit Deklination und Konjugation fluchten.
const ROW_LABEL_WIDTH := 132

## Der Halbsatz der Legende (ending_sheet.tscn, stats_screen.tscn), der nur fürs Lateinische
## gilt: Nur dort zeigt die Aufgabe eine Zelle (den Genitiv).
const LATIN_ONLY_LEGEND := ", oder sie steht schon in der Aufgabe wie der Genitiv"

## Feldfarben (self_modulate auf weißem Grund): ohne Träger, ungeübt, Stand 0 % und knapp unter
## der Meisterung, gemeistert.
const COLOR_ABSENT := Color(1, 1, 1, 0.04)
const COLOR_NEW := Color(0.42, 0.48, 0.6, 0.35)
const COLOR_LOW := Color(0.66, 0.26, 0.22, 0.65)
const COLOR_HIGH := Color(0.62, 0.56, 0.2, 0.65)
const COLOR_MASTERED := Color(0.22, 0.6, 0.32, 0.85)
const COLOR_HEAD := Color(1, 1, 1, 0)


## Die Tabelle einer Art ("decl" oder "conj") in `language`: { title, columns: [{text, hint}],
## rows: [{label, cells: [{text, unit, state, confidence}]}] }. `present`:
## Endings.present_units; `conf`: Confidence einer learnable_id, -1 ohne Record.
static func sheet(language: String, kind: String, present: Dictionary, conf: Callable,
		is_mastered: Callable) -> Dictionary:
	var morph := Endings.morphology(language)
	var columns: Dictionary = morph.sheet_columns(kind) if morph != null else {}
	var heads: Array = []
	for cls in columns:
		heads.append({"text": columns[cls], "hint": morph.class_label(kind, cls)})
	var rows: Array = []
	for table in (morph.sheet_tables(kind) if morph != null else []):
		var cells: Array = morph.CELLS[table]
		for i in cells.size():
			var row := {"label": morph.cell_label("%s.%s" % [table, cells[i]]), "cells": []}
			for cls in columns:
				var unit: String = morph.unit_at(table, cls, i)
				var id := Endings.learnable_id(language, unit)
				var confidence := float(conf.call(id))
				var state := "absent"
				if present.has(unit):
					state = "mastered" if is_mastered.call(id) else ("new" if confidence < 0.0 else "learning")
				row["cells"].append({"text": morph.ending_text(table, cls, i), "unit": unit,
						"state": state, "confidence": confidence})
			rows.append(row)
	return {"title": "Deklination" if kind == "decl" else "Konjugation", "columns": heads,
			"rows": rows, "language": language}


## Die Legende aus der Szene für die Tabellen in `language`.
static func legend(scene_text: String, language: String) -> String:
	return scene_text if language == "la" else scene_text.replace(LATIN_ONLY_LEGEND, "")


## Gemeistert und gesamt über die Endungen in `present`, je Lerneinheit einmal.
static func summary(present: Dictionary, is_mastered: Callable) -> Dictionary:
	var done := 0
	for unit in present:
		if is_mastered.call(Endings.learnable_id(str(present[unit]), unit)):
			done += 1
	return {"done": done, "total": present.size()}


## Hat die Tabelle mindestens eine Endung mit Träger?
static func has_present(table_sheet: Dictionary) -> bool:
	for row in table_sheet["rows"]:
		for cell in row["cells"]:
			if cell["state"] != "absent":
				return true
	return false


static func cell_color(cell: Dictionary) -> Color:
	match str(cell["state"]):
		"absent":
			return COLOR_ABSENT
		"new":
			return COLOR_NEW
		"mastered":
			return COLOR_MASTERED
	var share := clampf(float(cell["confidence"]) / PROGRESS.MASTERY_CONFIDENCE, 0.0, 1.0)
	return COLOR_LOW.lerp(COLOR_HIGH, share)


static func cell_note(cell: Dictionary) -> String:
	match str(cell["state"]):
		"absent":
			return "Wird hier nicht abgefragt: kein Wort trägt sie, oder sie steht schon in der Aufgabe (Genitiv)."
		"new":
			return "Noch nicht geübt."
		"mastered":
			return "✓ gemeistert · %d %%" % roundi(float(cell["confidence"]) * 100.0)
	return "%d %%" % roundi(float(cell["confidence"]) * 100.0)


func show_sheet(table_sheet: Dictionary) -> void:
	($Title as Label).text = str(table_sheet["title"])
	var grid := $Grid as GridContainer
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var heads: Array = table_sheet["columns"]
	grid.columns = heads.size() + 1
	_add(grid, "", COLOR_HEAD, "Caption").custom_minimum_size.x = ROW_LABEL_WIDTH
	for head in heads:
		Hints.attach(_add(grid, str(head["text"]), COLOR_HEAD, "Caption"), str(head["hint"]), "")
	for row in table_sheet["rows"]:
		var label := _add(grid, str(row["label"]), COLOR_HEAD, "Caption")
		label.custom_minimum_size.x = ROW_LABEL_WIDTH
		(label.get_node("Text") as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		for cell in row["cells"]:
			var box := _add(grid, str(cell["text"]), cell_color(cell),
					"Hint" if cell["state"] == "absent" else "")
			Hints.attach(box, Endings.morphology(str(table_sheet["language"])).unit_label(
					str(cell["unit"])), cell_note(cell))


func _add(grid: GridContainer, text: String, color: Color, variation: String) -> PanelContainer:
	var box := CELL_SCENE.instantiate() as PanelContainer
	box.self_modulate = color
	var label := box.get_node("Text") as Label
	label.text = text
	label.theme_type_variation = StringName(variation)
	grid.add_child(box)
	return box
