class_name EndingSheet
extends Control
## Overlay der Buchkarte: die Wahl der Mini-Bosse (ADR 0043) und, wo das Buch welche hat, der
## Stand der Endungen als Tabellen (EndingTable, ADR 0032). Esc oder das Kreuz schließen.

const SCENE := preload("res://scenes/ui/ending_sheet.tscn")
const ROW_SCENE := preload("res://scenes/ui/mini_boss_row.tscn")

## Name und Satz je Art (MiniBoss.KINDS).
const KIND_TEXT := {
	"forms": ["Formen-Boss", "Ein Skelett-Magier, der in die Formen seines Worts zerspringt."],
	"cloze": ["Lückentext-Golem", "Ein Steingolem mit einem kurzen Text, in dem Wörter fehlen."],
	"duel": ["Skelett-Champion", "Ein Duell Auge in Auge: Karten wählen, Antworten tippen."],
}


## Öffnet das Overlay über `parent`: Mini-Bosse aus `kinds` (die das Buch kennen kann), die
## Endungen in `present` (Endings.present_units), leer ohne.
static func open(parent: Node, present: Dictionary, kinds: Array = MiniBoss.KINDS) -> EndingSheet:
	var sheet := SCENE.instantiate() as EndingSheet
	parent.add_child(sheet)
	sheet.fill_mini_bosses(kinds)
	sheet.fill(present)
	return sheet


## Beschriftung von Knopf und Fenster: mit Endungen beides, sonst nur die Mini-Bosse.
static func label(has_endings: bool) -> String:
	return "Endungen & Mini-Bosse" if has_endings else "Mini-Bosse"


func _ready() -> void:
	(%CloseButton as BaseButton).pressed.connect(queue_free)
	Hints.attach(%CloseButton as Control, "Schließen", "", "Esc")


func fill_mini_bosses(kinds: Array) -> void:
	var off := Array(UserSettings.mini_boss_off())
	for kind: String in kinds:
		var row := ROW_SCENE.instantiate()
		%MiniBossRows.add_child(row)
		var text: Array = KIND_TEXT.get(kind, [kind, ""])
		(row.get_node("%Icon") as TextureRect).texture = Achievements.icon("mini_%s_1" % kind)
		var toggle := row.get_node("%Toggle") as CheckBox
		toggle.text = str(text[0])
		toggle.button_pressed = not kind in off
		toggle.toggled.connect(_on_kind_toggled.bind(kind))
		var wins := AchievementBook.mini_wins(kind)
		(row.get_node("%Detail") as Label).text = "%s %s" % [text[1],
				"Noch nicht besiegt." if wins == 0 else "%d-mal besiegt." % wins]


func _on_kind_toggled(on: bool, kind: String) -> void:
	var off := Array(UserSettings.mini_boss_off()).filter(func(k: String) -> bool: return k != kind)
	if not on:
		off.append(kind)
	UserSettings.set_mini_boss_off(PackedStringArray(off))


func fill(present: Dictionary) -> void:
	(%Title as Label).text = label(not present.is_empty()).to_upper()
	for node: Control in [%MiniBossHeading, %EndingsRule, %EndingsHeading, %Summary, %Legend,
			%DeclTable, %ConjTable]:
		node.visible = not present.is_empty()
	if present.is_empty():
		return
	var count := EndingTable.summary(present, PlayerProgress.is_mastered)
	(%Summary as Label).text = "%d von %d Endungen gemeistert" % [count["done"], count["total"]]
	var language := Endings.main_language(present)
	var legend := %Legend as Label
	legend.text = EndingTable.legend(legend.text, language)
	for table: EndingTable in [%DeclTable, %ConjTable]:
		var sheet := EndingTable.sheet(language, "decl" if table == %DeclTable else "conj", present,
				PlayerProgress.confidence.bind(-1.0), PlayerProgress.is_mastered)
		table.visible = EndingTable.has_present(sheet)
		table.show_sheet(sheet)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		queue_free()
