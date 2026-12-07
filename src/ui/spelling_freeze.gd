class_name SpellingFreeze
extends Control
## Standbild nach einem Treffer, der nicht ganz stimmte (ADR 0008, ADR 0010): die richtige
## Form groß in der Mitte, Schreibfehler rot (`SpellingMark`), fehlende Teile blau
## (`SpellingMissing`), über Akzenten ihr französischer Name. `started` meldet, wie lange
## das Bild steht; anhalten und die Kamera bewegen muss der Aufrufer (`zoom` in `play`,
## k von 0 = Spielbild bis 1 = herangefahren). Keine Taste beendet das Bild vorzeitig.

signal started(duration_ms: int)
signal finished()

## Dauern (ms, Echtzeit): Vorlauf, damit die Explosion noch Trümmer zeigt, dann Heranfahren,
## Stehen, Zurückfahren.
const LEAD_MS := 150
const ZOOM_IN_MS := 220
const HOLD_MS := 900
const ZOOM_OUT_MS := 250

const ACCENT_NAME_SCENE := preload("res://scenes/ui/accent_name.tscn")
## Die Namen der Zeichen, die der nachsichtige Vergleich faltet (AnswerEvaluator._DIACRITICS).
const ACCENT_NAMES := {
	"é": "accent aigu", "á": "accent aigu", "í": "accent aigu", "ó": "accent aigu",
	"ú": "accent aigu",
	"è": "accent grave", "à": "accent grave", "ù": "accent grave",
	"ê": "accent circonflexe", "â": "accent circonflexe", "î": "accent circonflexe",
	"ô": "accent circonflexe", "û": "accent circonflexe",
	"ë": "tréma", "ï": "tréma", "ÿ": "tréma",
	"ç": "cédille",
	"œ": "e dans l'o", "æ": "e dans l'a",
}
## Mindestabstand zweier Namen in einer Zeile (px); näher, steht der linke eine Zeile höher.
const NAME_GAP := 8.0

## Wartende Standbilder als [Form, Schreibfehler, Kamerafahrt, fehlende Teile];
## `finished` kommt nach dem letzten.
var _queue: Array = []
var _running := false

@onready var _word: RichTextLabel = %Word
## Die Aufgabe über der Lösung, nur nach einem Durchlass.
@onready var _prompt: Label = %Prompt
@onready var _names: Control = %Names


func is_busy() -> bool:
	return _running or not _queue.is_empty()


## Wie lange das Bild steht (ohne den Vorlauf).
static func duration_ms() -> int:
	return ZOOM_IN_MS + HOLD_MS + ZOOM_OUT_MS


## `marks`: Schreibfehler (AnswerEvaluator.spelling_marks), `missing`: fehlende Teile
## (AnswerEvaluator.missing_marks). Akzentnamen gibt es nur über den Schreibfehlern.
## `prompt`: die Aufgabe, nach einem Durchlass (ADR 0027), sonst leer.
func play(canonical: String, marks: PackedInt32Array, zoom := Callable(),
		missing := PackedInt32Array(), prompt := "") -> void:
	_queue.append([canonical, marks, zoom, missing, prompt])
	if not _running:
		_run()


func _run() -> void:
	_running = true
	while not _queue.is_empty():
		var next: Array = _queue.pop_front()
		await _show(next[0], next[1], next[2], next[3], next[4])
	visible = false
	_running = false
	finished.emit()


func _show(canonical: String, marks: PackedInt32Array, zoom: Callable,
		missing: PackedInt32Array, prompt: String) -> void:
	# Inhalt vor dem Einblenden setzen (docs/CONVENTIONS.md, „Oberfläche“).
	_prompt.text = prompt
	_prompt.visible = not prompt.is_empty()
	_word.text = markup(canonical, marks, get_theme_color("font_color", &"SpellingMark"),
			missing, get_theme_color("font_color", &"SpellingMissing"))
	_place_names(canonical, marks)
	modulate.a = 0.0
	visible = true
	await get_tree().create_timer(LEAD_MS / 1000.0, true, false, true).timeout
	started.emit(duration_ms())
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(self, "modulate:a", 1.0, ZOOM_IN_MS / 1000.0)
	if zoom.is_valid():
		tw.parallel().tween_method(zoom, 0.0, 1.0, ZOOM_IN_MS / 1000.0) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(HOLD_MS / 1000.0)
	tw.tween_property(self, "modulate:a", 0.0, ZOOM_OUT_MS / 1000.0)
	if zoom.is_valid():
		tw.parallel().tween_method(zoom, 1.0, 0.0, ZOOM_OUT_MS / 1000.0) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


## Vorwärmen (FxWarmup): Schleier und Schrift samt Markierung einmal mit `glyphs` zeigen.
## Danach cool_down().
func warm_up(glyphs: String) -> void:
	if is_busy():
		return
	_word.text = markup(glyphs, PackedInt32Array([0]),
			get_theme_color("font_color", &"SpellingMark"), PackedInt32Array([1]),
			get_theme_color("font_color", &"SpellingMissing"))
	_prompt.text = glyphs
	_prompt.visible = true
	_clear_names()
	var label := ACCENT_NAME_SCENE.instantiate() as Label
	label.text = glyphs
	_names.add_child(label)
	modulate.a = 1.0
	visible = true


func cool_down() -> void:
	if not is_busy():
		visible = false


## Die Namen der markierten Akzente als Gruppen { name, first, last } (Indizes in `text`).
## Derselbe Akzent mit höchstens einem Buchstaben dazwischen („été") wird ein Name über beiden.
static func accent_groups(text: String, marks: PackedInt32Array) -> Array:
	var groups: Array = []
	for i in marks:
		var name := str(ACCENT_NAMES.get(text[i].to_lower(), ""))
		if name.is_empty():
			continue
		if not groups.is_empty() and groups[-1]["name"] == name and i - int(groups[-1]["last"]) <= 2:
			groups[-1]["last"] = i
		else:
			groups.append({"name": name, "first": i, "last": i})
	return groups


## Setzt die Namen über ihre Buchstaben. Gemessen mit der Schrift des Wortes; das Wort steht
## zentriert in derselben Breite wie die Namenszeile.
func _place_names(text: String, marks: PackedInt32Array) -> void:
	_clear_names()
	var font := _word.get_theme_font(&"normal_font")
	var font_size := _word.get_theme_font_size(&"normal_font_size")
	var width := _names.custom_minimum_size.x
	var measure := func(part: String) -> float:
		return font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var left := (width - float(measure.call(text))) / 2.0
	var labels: Array[Label] = []
	for group in accent_groups(text, marks):
		var x0 := left + float(measure.call(text.substr(0, int(group["first"]))))
		var x1 := left + float(measure.call(text.substr(0, int(group["last"]) + 1)))
		var label := ACCENT_NAME_SCENE.instantiate() as Label
		label.text = str(group["name"])
		_names.add_child(label)
		label.position.x = (x0 + x1 - label.get_combined_minimum_size().x) / 2.0
		labels.append(label)
	# Überlappende Namen bilden eine Kette und wechseln die Zeile, der linke steht oben.
	var chain: Array[Label] = []
	for label in labels:
		if not chain.is_empty() and label.position.x < chain[-1].position.x \
				+ chain[-1].get_combined_minimum_size().x + NAME_GAP:
			chain.append(label)
		else:
			_stack(chain)
			chain = [label]
	_stack(chain)


## Eine Kette sich überlappender Namen: allein steht einer unten, direkt über dem Wort; sonst
## beginnt sie oben und wechselt dann ab.
func _stack(chain: Array[Label]) -> void:
	for k in chain.size():
		var row := 0 if chain.size() == 1 else (1 if k % 2 == 0 else 0)
		var height := chain[k].get_combined_minimum_size().y
		chain[k].position.y = _names.custom_minimum_size.y - height * (row + 1)


func _clear_names() -> void:
	for child in _names.get_children():
		_names.remove_child(child)
		child.free()


## BBCode für `text` mit den Zeichen an `marks` (Schreibfehler) und `missing` (fehlende
## Teile) farbig und unterstrichen; „[" wird maskiert.
static func markup(text: String, marks: PackedInt32Array, mark_color: Color,
		missing := PackedInt32Array(), missing_color := Color.BLUE) -> String:
	var out := ""
	var hex := mark_color.to_html(false)
	var missing_hex := missing_color.to_html(false)
	for i in text.length():
		var c := text[i]
		var shown := "[lb]" if c == "[" else c
		if marks.has(i):
			out += "[color=#%s][u]%s[/u][/color]" % [hex, shown]
		elif missing.has(i):
			out += "[color=#%s][u]%s[/u][/color]" % [missing_hex, shown]
		else:
			out += shown
	return out
