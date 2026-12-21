class_name ClozePanel
extends Control
## Die Tafel des Lückentext-Bosses (ADR 0041): der Text mit einem Feld je Lücke, darin grau
## der Hinweis, bis etwas getippt ist. Läuft in der Baum-Pause (`process_mode` ALWAYS). Enter und Tab gehen
## zur nächsten Lücke, Enter in der letzten gibt ab; danach zeigt sie die Lösungen, Enter schließt.

## Abgegeben: je Lücke der getippte Text, in der Reihenfolge von `gaps`.
signal submitted(typed: Array)
## Die Auflösung ist gelesen.
signal closed()

const WORD_SCENE := preload("res://scenes/battle/cloze_word.tscn")
const GAP_SCENE := preload("res://scenes/battle/cloze_gap.tscn")
## Zeichen, um die jedes Feld breiter ist als die längste Lösung des Texts.
const FIELD_SPARE := "mm"

## Die Zeile unter dem Titel beim Ausfüllen; ohne Zeitdruck (Wehrgang) EDIT_LEAD_UNTIMED.
const EDIT_LEAD := "Die Zeit steht, bis du abgibst. Enter oder Tab: nächste Lücke."
const EDIT_LEAD_UNTIMED := "Enter oder Tab: nächste Lücke."

enum Stage { CLOSED, EDIT, RESULT }

## Was beim Ausfüllen unter dem Titel steht; vor `open` setzen.
var edit_lead := EDIT_LEAD

@onready var _card: PanelContainer = %Card
@onready var _roll_top: NinePatchRect = %RollTop
@onready var _roll_bottom: NinePatchRect = %RollBottom
@onready var _right_side: Control = %RightSide
@onready var _divider_right: NinePatchRect = %DividerRight
@onready var _wanted: Label = %Wanted
@onready var _lead: Label = %Lead
@onready var _flow: HFlowContainer = %Flow
@onready var _tally: Label = %Tally
@onready var _submit: Button = %Submit
@onready var _confirm: ConfirmDialog = %Confirm

var _stage := Stage.CLOSED
## Je Lücke ihr Element aus GAP_SCENE, in der Reihenfolge von `gaps`.
var _gaps: Array[Control] = []
var _locked := false
## Die id des Texts, den `prepare` schon aufgebaut hat; leer: keiner.
var _built := ""


func _ready() -> void:
	hide()
	_card.resized.connect(_place_rolls)
	_right_side.resized.connect(_mirror_divider)
	_submit.pressed.connect(_on_submit_pressed)
	_confirm.confirmed.connect(func() -> void: _send())
	_confirm.cancelled.connect(func() -> void: _focus_gap(_first_empty()))


## Die Rollen liegen über der oberen und unteren Kante des Pergaments, die untere gespiegelt
## (Szene: Maßstab ±0,75); ein Container ließe sie nicht über seinen Rand.
func _place_rolls() -> void:
	var width := _card.size.x / _roll_top.scale.x
	_roll_top.size = Vector2(width, _roll_top.size.y)
	_roll_bottom.size = Vector2(width, _roll_bottom.size.y)
	_roll_bottom.position = Vector2(0.0, _card.size.y)


## Die rechte Zierlinie ist die linke, gespiegelt: die Raute zeigt zum Text.
func _mirror_divider() -> void:
	_divider_right.size = _right_side.size
	_divider_right.pivot_offset = _right_side.size / 2.0
	_divider_right.scale = Vector2(-1.0, 1.0)


## Baut die Tafel zu `cloze` schon versteckt auf, damit `open` sie nur noch zeigt.
func prepare(cloze: Dictionary) -> void:
	_build(cloze)
	_built = str(cloze.get("id", ""))


## Zeigt `cloze` (ein Eintrag der Kategorie `cloze`) zum Ausfüllen.
func open(cloze: Dictionary) -> void:
	if _built.is_empty() or _built != str(cloze.get("id", "")):
		_build(cloze)
	_built = ""
	_tally.text = "%d Lücken" % _gaps.size()
	_submit.text = "Abgeben"
	_stage = Stage.EDIT
	_locked = false
	show()
	_focus_gap(0)


func _build(cloze: Dictionary) -> void:
	for child in _flow.get_children():
		_flow.remove_child(child)
		child.queue_free()
	_gaps.clear()
	var gaps: Array = cloze.get("gaps", [])
	_gaps.resize(gaps.size())
	var width := _field_width(gaps)
	var last_gap: Control = null
	for part in ClozeBoss.segments(str(cloze.get("text", ""))):
		if part.has("gap"):
			var n := int(part["gap"])
			last_gap = _add_gap(gaps[n], width)
			_gaps[n] = last_gap
			continue
		var text := str(part["text"])
		# Satzzeichen direkt hinter einer Lücke bleiben an ihr hängen.
		if last_gap != null and not text.is_empty() and text[0] != " ":
			var cut := text.find(" ")
			var tail := text if cut < 0 else text.substr(0, cut)
			var tail_label := last_gap.get_node("%Tail") as Label
			tail_label.text = tail
			tail_label.visible = true
			text = "" if cut < 0 else text.substr(cut)
		last_gap = null
		for word in text.split(" ", false):
			var label := WORD_SCENE.instantiate() as Label
			label.text = word
			_flow.add_child(label)
	var wanted := ClozeBoss.wanted(cloze)
	_wanted.text = "Gesucht: " + wanted
	_wanted.visible = not wanted.is_empty()
	_lead.text = edit_lead


## Schließt ohne Meldung (Rasten, Wellenende).
func dismiss() -> void:
	_stage = Stage.CLOSED
	_confirm.hide()
	hide()


func is_open() -> bool:
	return _stage != Stage.CLOSED


## Sperrt die Eingabe (Rückfrage des Gerüsts) oder gibt sie wieder frei.
func set_locked(on: bool) -> void:
	_locked = on
	for gap in _gaps:
		(gap.get_node("%Field") as LineEdit).editable = not on and _stage == Stage.EDIT
	_submit.disabled = on
	if not on:
		if _stage == Stage.EDIT:
			_focus_gap(_first_empty())
		elif _stage == Stage.RESULT:
			_submit.grab_focus()


## Zeigt das Ergebnis aus ClozeBoss.judge: in jeder Lücke die Form des Buchs, grün oder rot,
## nachsichtig Getroffenes mit den Markierungen des Standbilds (ADR 0010).
func show_result(rows: Array) -> void:
	var hits := 0
	for i in mini(rows.size(), _gaps.size()):
		var row: Dictionary = rows[i]
		var gap := _gaps[i]
		var field := gap.get_node("%Field") as LineEdit
		var answer := gap.get_node("%Answer") as RichTextLabel
		answer.custom_minimum_size = field.size
		field.visible = false
		answer.visible = true
		var text := str(row.get("answer", ""))
		if bool(row.get("hit", false)):
			hits += 1
			answer.theme_type_variation = &"ClozeRight"
			answer.text = "[b]✓ [/b]" + SpellingFreeze.markup(text, row.get("marks", PackedInt32Array()),
					get_theme_color("font_color", &"SpellingMark"), row.get("missing", PackedInt32Array()),
					get_theme_color("font_color", &"SpellingMissing"))
		else:
			answer.theme_type_variation = &"ClozeWrong"
			answer.text = "[b]✕ [u]%s[/u][/b]" % text
	_tally.text = "%d von %d richtig" % [hits, rows.size()]
	_lead.text = "Grün trifft den Golem, Rot trifft die Festung."
	_submit.text = "Weiter"
	_submit.disabled = _locked
	_stage = Stage.RESULT
	_submit.grab_focus()


## Was in den Feldern steht, in der Reihenfolge von `gaps`.
func typed() -> Array:
	var out: Array = []
	for gap in _gaps:
		out.append((gap.get_node("%Field") as LineEdit).text)
	return out


func _add_gap(gap: Dictionary, width: float) -> Control:
	var node := GAP_SCENE.instantiate() as Control
	_flow.add_child(node)
	var field := node.get_node("%Field") as LineEdit
	field.custom_minimum_size.x = width
	field.text_submitted.connect(func(_text: String) -> void: _on_field_submitted(field))
	field.placeholder_text = str(gap.get("hint", ""))
	return node


## Alle Felder gleich breit, damit die Breite die Lösung nicht verrät; Platz für die längste
## Lösung und den längsten Hinweis.
func _field_width(gaps: Array) -> float:
	var longest := ""
	for gap in gaps:
		for text in [str(gap.get("answer", "")), str(gap.get("hint", ""))]:
			if text.length() > longest.length():
				longest = text
	var font := get_theme_font("font", &"ClozeGap")
	var size := get_theme_font_size("font_size", &"ClozeGap")
	var style := get_theme_stylebox("normal", &"ClozeGap")
	return font.get_string_size(longest + FIELD_SPARE, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x \
			+ style.get_minimum_size().x


func _on_field_submitted(field: LineEdit) -> void:
	if _locked or _stage != Stage.EDIT:
		return
	var at := -1
	for i in _gaps.size():
		if _gaps[i].get_node("%Field") == field:
			at = i
	if at >= 0 and at < _gaps.size() - 1:
		_focus_gap(at + 1)
	else:
		_on_submit_pressed()


func _on_submit_pressed() -> void:
	if _locked:
		return
	if _stage == Stage.RESULT:
		_stage = Stage.CLOSED
		hide()
		closed.emit()
		return
	if _stage != Stage.EDIT:
		return
	var empty := typed().filter(func(t: String) -> bool: return t.strip_edges().is_empty()).size()
	if empty > 0:
		_confirm.ask("Noch %d %s frei" % [empty, "Lücke" if empty == 1 else "Lücken"],
				"Eine leere Lücke zählt als Fehler und trifft die Festung.",
				"Abgeben", "Weiter ausfüllen")
		return
	_send()


func _send() -> void:
	if _stage != Stage.EDIT:
		return
	for gap in _gaps:
		(gap.get_node("%Field") as LineEdit).editable = false
	submitted.emit(typed())


func _first_empty() -> int:
	var texts := typed()
	for i in texts.size():
		if str(texts[i]).strip_edges().is_empty():
			return i
	return 0


func _focus_gap(i: int) -> void:
	if i < 0 or i >= _gaps.size() or _locked:
		return
	var field := _gaps[i].get_node("%Field") as LineEdit
	field.grab_focus()
	field.caret_column = field.text.length()
