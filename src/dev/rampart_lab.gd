extends Control
## Werkbank des Wehrgangs (ADR 0035): das Gerüst (`Fight`, ADR 0040) mit dem Wehrgang über den
## Begriffen eines Buchs, ohne Buchung.
##   -- --book=<buch> --unit=<n>   welche Begriffe (Vorgabe: das erste Buch mit Begriffen)
##   -- --tier=<0..4>              Festungsstufe (Vorgabe: aus dem Lernstand)
##   -- --shoot [--miss | --hit | --bolt]   Bild nach reports/rampart/, nach einem Fehlschuss,
##                                 mitten im Schuss nach einer richtigen Wahl oder mit dem
##                                 Bolzen des Monsters kurz nach dem Abschuss
##   -- --shoot --xp               Bild mit dem „+N XP“ nach einem Treffer
##   -- --shoot --blast            Bild der Explosion nach einem Treffer, immer mit Explosionspfeil
##   -- --shoot --mastered         Bild der Feier für einen gemeisterten Begriff
##   -- --explosive                mit Explosionspfeil, auch ohne die Fähigkeit
##   -- --shoot --end | --lost     Bild des Abschlusses (WaveStats) in seiner höchsten Form
##                                 (Aufstieg, Kiste) oder nach der Niederlage
##   -- --shoot --next             Bild der zweiten Stufe des Abschlusses (Sitzungsbilanz)
##   -- --shoot --pause            Bild der Pause
##   -- --rest                     spielt wie ein Lauf von der Karte, der rasten darf (Profil
##                                 `zz-rampart-lab`; rastet nur, wer „Rasten“ wählt)
##   -- --shoot --rest --next      Stufe 2 mit „⟵ Rasten“
##   -- --shoot --rest --ask       Bild der Rückfrage „Rasten?“ (Esc mitten in Welle 2)
##   -- --shoot --grow             Bild des Festungsausbaus an der Wellengrenze
##   -- --shoot --reveal           Bild der Auflösung mit der längsten Karte des Buchs
##   -- --wave=<n>                 beginnt mit Welle n (mehr Monster ab 3 und 5)
##   -- --slot=<0..6>              wählt das Monster auf diesem Platz (Vorgabe bei --miss,
##                                 --hit, --bolt, --xp und --blast: 3, sonst keins)
##   -- --scenario                 wählt ein Monster mit Fallbeispiel (startet neu, bis eins da ist)
##   -- --outlines                 zeichnet die Klickflächen der Monster
## Der Knopf „Neu“ startet den Kampf neu, „Stufe“ mit der nächsten Festungsstufe.

const FIGHT_SCENE := preload("res://scenes/battle/fight.tscn")
const FORM_SCENE := preload("res://scenes/battle/rampart_form.tscn")
const SHOT_DIR := "res://reports/rampart"
## Wie lange vor der Aufnahme gewartet wird (s): Monster steigen aus dem Boden.
const SETTLE := 2.5
## Rastplatz der Werkbank mit --rest; leer, solange niemand „Rasten“ wählt.
const REST_PROFILE := "zz-rampart-lab"
## Wie lange (s) nach dem Ausbau das Bild bei --grow entsteht: Aufleuchten noch sichtbar.
const GROW_SHOT_DELAY := 0.1

## Wie lange (s) nach der richtigen Wahl das Bild bei --hit entsteht: Bogen gespannt.
const HIT_SHOT_DELAY := 0.3
## Wie lange (s) nach der falschen Wahl das Bild bei --bolt entsteht: Bolzen kurz nach dem Abschuss.
const BOLT_SHOT_DELAY := RampartStage.RELEASE_TIME + 0.15
## Wie lange (s) nach dem Treffer das Bild bei --xp entsteht: Schild groß, noch deckend.
const XP_SHOT_DELAY := 0.4
## Wie lange (s) nach dem Einschlag das Bild bei --blast entsteht: Feuerball groß, Nachbarn zucken.
const BLAST_SHOT_DELAY := 0.25
## Wie lange (s) nach dem Start der Feier das Bild bei --mastered entsteht: Schrift steht.
const MASTERED_SHOT_DELAY := 0.6
## Punkte und Erfahrung, mit denen --end und --lost den Abschluss zeigen.
const END_SCORE := 500
const END_XP := 62
## Neustarts, bis eine Welle ein Fallbeispiel stellt.
const SCENARIO_TRIES := 10

var _fight: Fight
var _form: RampartForm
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
	_form = FORM_SCENE.instantiate()
	_form.book_results = false
	_fight = FIGHT_SCENE.instantiate()
	_fight.form = _form
	_fight.auto_start = false
	_fight.book_results = false
	var books := ContentRegistry.term_books()
	var book := _arg("book", books[0] if not books.is_empty() else "")
	var units := ContentRegistry.term_units(book)
	var unit := int(_arg("unit", str(units.front()) if not units.is_empty() else "0"))
	if _has_arg("rest"):
		_fight.profile = REST_PROFILE
		RunRequest.start_level(MapLevel.combine(MapLevel.levels_for(book, unit, 0, [],
				ContentRegistry.term_topics(book, unit), false),
				[MapLevel.RAMPART_KEY]))
	add_child(_fight)
	move_child(_fight, 0)
	_form.use_terms(ContentRegistry.terms_of(book, unit), _tier)
	_fight.begin()
	if _has_arg("explosive") or _has_arg("blast"):
		_form._stage.explosive = true
	var first := int(_arg("wave", "1"))
	if first > 1:
		_fight._start_wave(first)
	(%NextTier as Button).text = "Stufe %d" % _form.tier


func _process(_delta: float) -> void:
	if _outlines != null:
		_outlines.queue_redraw()


func _draw_outlines() -> void:
	var stage := _form.get_node("%Stage") as RampartStage
	for slot in RampartStage.SLOTS.size():
		var shape := stage.outline(slot)
		if shape.size() > 2:
			shape.append(shape[0])
			_outlines.draw_polyline(shape, Color.YELLOW, 2.0)


func _next_tier() -> void:
	_tier = (maxi(_tier, _form.tier) + 1) % (FortressTier.MAX_TIER + 1)
	_restart()


func _shoot() -> void:
	await get_tree().create_timer(SETTLE).timeout
	var name := "rampart" if _tier < 0 else "rampart_t%d" % _tier
	if _has_arg("scenario"):
		name += "_scenario"
		_form._select(await _scenario_slot())
	var slot := int(_arg("slot", "3" if _has_arg("miss") or _has_arg("xp") or _has_arg("blast") or _has_arg("hit") or _has_arg("bolt") else "-1"))
	if slot >= 0:
		_form._select(slot)
		await get_tree().create_timer(RampartStage.TURN_TIME + 0.1).timeout
		name += "_slot%d" % slot
	if not _arg("wave", "").is_empty():
		name += "_w%d" % _form.wave
	if _has_arg("bolt"):
		var q: Dictionary = _form.selected_question()
		_form.choose(0 if int(q["answer"]) != 0 else 1)
		await get_tree().create_timer(BOLT_SHOT_DELAY).timeout
		name += "_bolt"
	elif _has_arg("miss"):
		var q: Dictionary = _form.selected_question()
		await _form.choose(0 if int(q["answer"]) != 0 else 1)
		name += "_miss"
	elif _has_arg("hit"):
		_form.choose(int(_form.selected_question()["answer"]))
		await get_tree().create_timer(HIT_SHOT_DELAY).timeout
		name += "_hit"
	elif _has_arg("blast"):
		_form.choose(int(_form.selected_question()["answer"]))
		await _form._stage.impact
		await get_tree().create_timer(BLAST_SHOT_DELAY).timeout
		name += "_blast"
	elif _has_arg("xp"):
		await _form.choose(int(_form.selected_question()["answer"]))
		await get_tree().create_timer(XP_SHOT_DELAY).timeout
		name += "_xp"
	elif _has_arg("end") or _has_arg("lost") or _has_arg("next"):
		_form._wave_xp = END_XP
		_form._wave_score = END_SCORE
		_form._wave_correct = 5
		_fight._level_at_start = PlayerLevel.level - 1
		if _has_arg("lost"):
			_form._lose()
		else:
			_form._end_wave()
		if _has_arg("next"):
			_open_chest()
			(_fight.get_node("%WaveStats").get_node("%ResultContinue") as Button).pressed.emit()
		await get_tree().create_timer(XP_SHOT_DELAY).timeout
		name += "_lost" if _has_arg("lost") else "_next" if _has_arg("next") else "_end"
	elif _has_arg("mastered"):
		var id := str((_form._slots.values()[0]["question"] as Dictionary)["learnable_id"])
		_form.ledger.celebration.celebrate(MasteryCelebration.Kind.TERM, id.get_slice(":", 2))
		await get_tree().create_timer(MASTERED_SHOT_DELAY).timeout
		name += "_mastered"
	elif _has_arg("pause"):
		_fight.frame.toggle_pause()
		name += "_pause"
	elif _has_arg("ask"):
		_fight._ask_leave()
		await RenderingServer.frame_post_draw
		name += "_ask"
	elif _has_arg("grow"):
		_form.show_fortress(mini(_form.tier + 1, FortressTier.MAX_TIER), FortressTier.health_bonus(1))
		await get_tree().create_timer(GROW_SHOT_DELAY).timeout
		name += "_grow"
	elif _has_arg("reveal"):
		_form._played.assign([_longest_card()])
		_form._end_wave()
		await get_tree().create_timer(XP_SHOT_DELAY).timeout
		name += "_reveal_%dx%d" % [get_window().size.x, get_window().size.y]
	if _has_arg("rest"):
		name += "_rest"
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
	for term: Dictionary in _form._terms:
		for direction: String in TermQuiz.directions_of(term):
			var prompts: Array = TermQuiz.scenarios_of(term) \
					if direction == TermQuiz.SCENARIO_TO_TERM else [TermQuiz.prompt_of(term, direction)]
			for prompt in prompts:
				var answer := TermQuiz.answer_of(term, direction)
				var source := TermQuiz.objective_line(term)
				var length := str(prompt).length() + answer.length() + source.length()
				if length > longest:
					longest = length
					best = {"ask": _form.ASK[direction], "prompt": prompt, "answers": [answer],
							"source": source, "leaked": false}
	return best


## Öffnet die Kiste des Abschlusses, wie zwei Sekunden Drücken.
func _open_chest() -> void:
	var chest := _fight.get_node("%WaveStats").get_node("%Chest") as TreasureChest
	if chest.visible and not chest.is_open():
		chest.begin_hold()
		chest.hold(TreasureChest.HOLD_TIME)


## Ein Platz, dessen Frage ein Fallbeispiel zeigt; startet die Welle neu, bis einer da ist.
func _scenario_slot() -> int:
	for attempt in SCENARIO_TRIES:
		for slot: int in _form._slots:
			var q: Dictionary = _form._slots[slot]["question"]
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
