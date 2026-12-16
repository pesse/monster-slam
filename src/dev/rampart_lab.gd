extends Control
## Werkbank des Wehrgangs (ADR 0035): der Kampf über den Begriffen eines Buchs, ohne Buchung.
##   -- --book=<buch> --unit=<n>   welche Begriffe (Vorgabe: das erste Buch mit Begriffen)
##   -- --tier=<0..4>              Festungsstufe (Vorgabe: aus dem Lernstand)
##   -- --shoot [--miss | --hit | --bolt]   Bild nach reports/rampart/, nach einem Fehlschuss,
##                                 mitten im Schuss nach einer richtigen Wahl oder mit dem
##                                 Bolzen des Monsters kurz nach dem Abschuss
##   -- --shoot --xp               Bild mit dem „+N XP“ nach einem Treffer
##   -- --shoot --blast            Bild der Explosion nach einem Treffer, immer mit Explosionspfeil
##   -- --explosive                mit Explosionspfeil, auch ohne die Fähigkeit
##   -- --shoot --end | --lost     Bild des Abschlusses in seiner höchsten Form (Aufstieg,
##                                 Kiste) oder nach der Niederlage
##   -- --shoot --reveal           Bild der Auflösung mit der längsten Karte des Buchs
##   -- --wave=<n>                 beginnt mit Welle n (mehr Monster ab 3 und 5)
##   -- --slot=<0..6>              wählt das Monster auf diesem Platz (Vorgabe bei --miss,
##                                 --hit, --bolt, --xp und --blast: 3, sonst keins)
##   -- --scenario                 wählt ein Monster mit Fallbeispiel (startet neu, bis eins da ist)
##   -- --outlines                 zeichnet die Klickflächen der Monster
## Der Knopf „Neu“ startet den Kampf neu, „Stufe“ mit der nächsten Festungsstufe.

const FIGHT_SCENE := preload("res://scenes/battle/rampart_fight.tscn")
const SHOT_DIR := "res://reports/rampart"
## Wie lange vor der Aufnahme gewartet wird (s): Monster steigen aus dem Boden.
const SETTLE := 2.5

## Wie lange (s) nach der richtigen Wahl das Bild bei --hit entsteht: Bogen gespannt.
const HIT_SHOT_DELAY := 0.3
## Wie lange (s) nach der falschen Wahl das Bild bei --bolt entsteht: Bolzen kurz nach dem Abschuss.
const BOLT_SHOT_DELAY := RampartStage.RELEASE_TIME + 0.15
## Wie lange (s) nach dem Treffer das Bild bei --xp entsteht: Schild groß, noch deckend.
const XP_SHOT_DELAY := 0.4
## Wie lange (s) nach dem Einschlag das Bild bei --blast entsteht: Feuerball groß, Nachbarn zucken.
const BLAST_SHOT_DELAY := 0.25
## Punkte und Erfahrung, mit denen --end und --lost den Abschluss zeigen.
const END_SCORE := 500
const END_XP := 62
## Neustarts, bis eine Welle ein Fallbeispiel stellt.
const SCENARIO_TRIES := 10

var _fight: Control
var _tier := -1
var _outlines: Control


func _ready() -> void:
	(%Restart as Button).pressed.connect(_restart)
	(%NextTier as Button).pressed.connect(_next_tier)
	_tier = int(_arg("tier", "-1"))
	_restart()
	if _has_arg("outlines"):
		_outlines = Control.new()
		_outlines.set_anchors_preset(Control.PRESET_FULL_RECT)
		_outlines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_outlines)
		_outlines.draw.connect(_draw_outlines)
	if _has_arg("shoot"):
		_shoot.call_deferred()


func _restart() -> void:
	if _fight != null:
		_fight.queue_free()
	_fight = FIGHT_SCENE.instantiate()
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	move_child(_fight, 0)
	var books := ContentRegistry.term_books()
	var book := _arg("book", books[0] if not books.is_empty() else "")
	var units := ContentRegistry.term_units(book)
	var unit := int(_arg("unit", str(units.front()) if not units.is_empty() else "0"))
	_fight.begin(ContentRegistry.terms_of(book, unit), _tier)
	if _has_arg("explosive") or _has_arg("blast"):
		_fight._stage.explosive = true
	var first := int(_arg("wave", "1"))
	if first > 1:
		_fight.wave = first - 1
		_fight._slots.clear()
		for slot in RampartStage.SLOTS.size():
			_fight._stage.clear(slot)
		_fight._start_wave()
	(%NextTier as Button).text = "Stufe %d" % _fight.tier


func _process(_delta: float) -> void:
	if _outlines != null:
		_outlines.queue_redraw()


func _draw_outlines() -> void:
	var stage := _fight.get_node("%Stage") as RampartStage
	for slot in RampartStage.SLOTS.size():
		var shape := stage.outline(slot)
		if shape.size() > 2:
			shape.append(shape[0])
			_outlines.draw_polyline(shape, Color.YELLOW, 2.0)


func _next_tier() -> void:
	_tier = (maxi(_tier, _fight.tier) + 1) % (FortressTier.MAX_TIER + 1)
	_restart()


func _shoot() -> void:
	await get_tree().create_timer(SETTLE).timeout
	var name := "rampart" if _tier < 0 else "rampart_t%d" % _tier
	if _has_arg("scenario"):
		name += "_scenario"
		_fight._select(await _scenario_slot())
	var slot := int(_arg("slot", "3" if _has_arg("miss") or _has_arg("xp") or _has_arg("blast") or _has_arg("hit") or _has_arg("bolt") else "-1"))
	if slot >= 0:
		_fight._select(slot)
		await get_tree().create_timer(RampartStage.TURN_TIME + 0.1).timeout
		name += "_slot%d" % slot
	if not _arg("wave", "").is_empty():
		name += "_w%d" % _fight.wave
	if _has_arg("bolt"):
		var q: Dictionary = _fight.selected_question()
		_fight.choose(0 if int(q["answer"]) != 0 else 1)
		await get_tree().create_timer(BOLT_SHOT_DELAY).timeout
		name += "_bolt"
	elif _has_arg("miss"):
		var q: Dictionary = _fight.selected_question()
		await _fight.choose(0 if int(q["answer"]) != 0 else 1)
		name += "_miss"
	elif _has_arg("hit"):
		_fight.choose(int(_fight.selected_question()["answer"]))
		await get_tree().create_timer(HIT_SHOT_DELAY).timeout
		name += "_hit"
	elif _has_arg("blast"):
		_fight.choose(int(_fight.selected_question()["answer"]))
		await _fight._stage.impact
		await get_tree().create_timer(BLAST_SHOT_DELAY).timeout
		name += "_blast"
	elif _has_arg("xp"):
		await _fight.choose(int(_fight.selected_question()["answer"]))
		await get_tree().create_timer(XP_SHOT_DELAY).timeout
		name += "_xp"
	elif _has_arg("end") or _has_arg("lost"):
		_fight._wave_xp = END_XP
		_fight._wave_score = END_SCORE
		_fight._wave_correct = 5
		_fight._level_at_start = PlayerLevel.level - 1
		if _has_arg("end"):
			_fight._end_wave()
		else:
			_fight._lose()
		await get_tree().create_timer(XP_SHOT_DELAY).timeout
		name += "_end" if _has_arg("end") else "_lost"
	elif _has_arg("reveal"):
		_fight._played.assign([_longest_card()])
		_fight._end_wave()
		await get_tree().create_timer(XP_SHOT_DELAY).timeout
		name += "_reveal_%dx%d" % [get_window().size.x, get_window().size.y]
	if _outlines != null:
		name += "_outlines"
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path(SHOT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.png" % [dir, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("rampart_lab: ", path)
	get_tree().quit()


## Die Karte mit dem längsten Text aus Frage, Antwort und Lernziel.
func _longest_card() -> Dictionary:
	var best := {}
	var longest := -1
	for term: Dictionary in _fight._terms:
		for direction: String in TermQuiz.directions_of(term):
			var prompts: Array = TermQuiz.scenarios_of(term) \
					if direction == TermQuiz.SCENARIO_TO_TERM else [TermQuiz.prompt_of(term, direction)]
			for prompt in prompts:
				var answer := TermQuiz.answer_of(term, direction)
				var source := TermQuiz.objective_line(term)
				var length := str(prompt).length() + answer.length() + source.length()
				if length > longest:
					longest = length
					best = {"ask": _fight.ASK[direction], "prompt": prompt, "answers": [answer],
							"source": source, "leaked": false}
	return best


## Ein Platz, dessen Frage ein Fallbeispiel zeigt; startet die Welle neu, bis einer da ist.
func _scenario_slot() -> int:
	for attempt in SCENARIO_TRIES:
		for slot: int in _fight._slots:
			var q: Dictionary = _fight._slots[slot]["question"]
			if q["direction"] == TermQuiz.SCENARIO_TO_TERM:
				return slot
		_restart()
		await get_tree().create_timer(SETTLE).timeout
	return 0


func _has_arg(name: String) -> bool:
	return OS.get_cmdline_user_args().has("--" + name)


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return fallback
