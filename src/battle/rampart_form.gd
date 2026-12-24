class_name RampartForm
extends FightForm
## Der Wehrgang als Form im Gerüst `Fight` (ADR 0035, ADR 0040): Fachbegriffe als Multiple
## Choice ohne Zeitdruck. Wellen in der Auswahl des Wellenkampfs (WaveGenerator.ordered),
## je Begriff eine Frage (TermQuiz.pick_wave), bis die Mauer fällt (ADR 0040, Punkt 8); gebucht wird nur der erste Versuch je Monster. Eine falsche Karte kostet die
## Mauer `miss_damage`, das Monster bleibt stehen. Leben und Rüstung stehen nur in GameState.
## Karten per Maus, Ziehen schwenkt die Kamera; ←/→ und Tab wechseln das Monster. Jede
## fünfte Welle bringt den Lückentext-Golem, wenn ein Text passt (ADR 0041, Nachtrag).

## Monster in der ersten Welle; nach je WAVES_PER_EXTRA Wellen kommt eines dazu, bis jeder
## Platz der Bühne besetzt ist.
const WAVE_SIZE := 5
const WAVES_PER_EXTRA := 2
## Schaden eines Bolzens in der ersten Welle und der Zuwachs je weiterer Welle (HP).
const MISS_DAMAGE := 10
const MISS_DAMAGE_PER_WAVE := 4
## So lange (s) bleibt das „+N XP“ des letzten Monsters frei, bevor die Welle endet.
const LAST_XP_TIME := 0.9
## Ab diesem Weg (px) ist ein Druck auf die Maus ein Ziehen, kein Klick.
const DRAG_START := 8.0
const ASK_TERM := "Was bedeutet dieser Begriff?"
const ASK_DEFINITION := "Welcher Begriff passt zu dieser Beschreibung?"
const ASK_SCENARIO := "Welcher Begriff passt zu dieser Situation?"
## Frage über der Blase je Richtung.
const ASK := {TermQuiz.TERM_TO_DEF: ASK_TERM, TermQuiz.DEF_TO_TERM: ASK_DEFINITION,
		TermQuiz.SCENARIO_TO_TERM: ASK_SCENARIO}
const EMPTY_TEXT := "Diese Unit hat keine Fachbegriffe."
## Aufleuchten nach einer Wahl: richtig, falsch.
const HIT_FLASH := Color(0.2, 0.85, 0.35, 0.3)
const MISS_FLASH := Color(0.9, 0.15, 0.1, 0.35)
## Aufleuchten der gewachsenen Mauer und wie lange (s) der Ausbau steht, bevor es weitergeht.
const GROWN_FLASH := Color(1.0, 0.85, 0.3, 0.4)
const GROWN_TIME := 1.2
## Wie das Gerüst Auflösung und Abschluss für den Wehrgang zeigt (`presentation`).
const PRESENTATION := {"reveal_title": "Deine Aufgaben — die richtigen Antworten",
		"reveal_reportable": false, "reveal_max_hold_time": 6.0,
		"missed_name": "Falsch beim ersten Versuch", "stats": {"shop": false}}

## Ob Antworten in PlayerProgress, Punkte und Erfahrung in PlayerLevel gehen und
## `rampart_answered` kommt; aus für Tests. Vor `start_run` setzen.
var book_results := true
## Was gebucht wurde: [{ learnable_id, correct }], für Tests.
var booked: Array = []
## Läuft die Kamerafahrt beim Kampfstart noch (`zoom`)?
var _flying := false

## Die Festungsstufe, die die Mauer zeigt (0..4; `show_fortress`).
var tier := 0
var wave := 0
## Die feste Stufe aus `use_terms`, unter 0 aus dem Lernstand.
var _fixed_tier := -1
## Platz -> { question, tried: bool, locked: Array[int] }
var _slots: Dictionary = {}
var _selected := -1
## Das zuletzt gewählte Monster dieser Welle; von dort geht es zum nächsten.
var _last := -1
## Wo die Maustaste gedrückt wurde; INF, solange sie oben ist.
var _press := Vector2.INF
var _dragging := false
## Ob Begriffe gesetzt sind (`use_terms`); sonst kommen sie beim Start aus RunRequest.
var _has_terms := false
var _terms: Array = []
var _topics: Array = []
var _pool: Array = []
var _rng := RandomNumberGenerator.new()
## Ist nach der letzten Welle im Pool nichts mehr neu oder fällig (WaveStats `nothing_due`)?
var _nothing_due := false
## Monster der laufenden Welle, auch die schon gefallenen.
var _wave_total := 0
## Ein Schuss fliegt; solange zählt keine Karte.
var _busy := false
var _over := false
var _input_enabled := false
var _wave_score := 0
var _wave_correct := 0
var _wave_missed := 0
## Ob die Mauer in dieser Welle Schaden nahm, auch von einem späteren Versuch.
var _wave_damaged := false
## Tiefster HP-Stand der laufenden Welle, für das Comeback (Badges.wave_won).
var _wave_low_hp := 0
## Die Fragen dieser Welle mit einem Versuch, als Karten der Auflösung (LeakReveal.play).
var _played: Array = []
## Verdiente Erfahrung dieser Welle.
var _wave_xp := 0
## Der Lückentext der Welle: { cloze, questions: [Frage je Lücke] }; leer ohne oder gebucht.
var _cloze: Dictionary = {}
## Wann welcher Lückentext zuletzt drankam, über Läufe hinweg.
var _cloze_history := ClozeHistory.new()
## Die Tafel ist offen, bis zum Schließen der Auflösung.
var _cloze_open := false
var _cloze_since_ms := -1
## Das Ergebnis der Abgabe (ClozeBoss.judge), bis die Tafel geschlossen wird.
var _cloze_rows: Array = []
## Zählt hoch, wenn eine Welle beginnt oder endet; ein Auftritt, der darüber wartet, verfällt.
var _wave_gen := 0
var _evaluator := AnswerEvaluator.new()

@onready var _field: Control = %Field
@onready var _stage: RampartStage = %Stage
@onready var _flash: ColorRect = %Flash
@onready var _prompt_bubble: SpeechBubble = %PromptBubble
@onready var _prompt_hint: Label = %PromptHint
@onready var _prompt_text: Label = %PromptText
@onready var _next_monster: Button = %NextMonster
@onready var _answers: GridContainer = %Answers
@onready var _bar_place: Control = %BarPlace
@onready var _cloze_panel: ClozePanel = %ClozePanel
@onready var _banner: MiniBossBanner = %MiniBossBanner


func _ready() -> void:
	_rng.randomize()
	_field.gui_input.connect(_on_field_input)
	_next_monster.pressed.connect(_step.bind(1))
	for i in _answers.get_child_count():
		(_answers.get_child(i) as Button).pressed.connect(choose.bind(i))
	_stage.setup(BattleTheme.for_level(RunRequest.theme_level()))
	_cloze_panel.edit_lead = ClozePanel.EDIT_LEAD_UNTIMED
	_cloze_panel.submitted.connect(_on_cloze_submitted)
	_cloze_panel.closed.connect(_on_cloze_closed)
	SaveCoordinator.register(_cloze_history)
	_select(-1)


func _exit_tree() -> void:
	SaveCoordinator.unregister(_cloze_history)


## Setzt die Begriffe einer Unit (wie ContentRegistry.terms_of) vor dem Start; gefragt
## werden die der Themen `topics`, leer alle. Falsche Karten kommen aus der ganzen Unit, die
## Stufe auch; `fortress_tier` unter 0 nimmt sie aus dem Lernstand (wall_tier), nach jeder
## Welle neu. Ohne Aufruf kommen die Begriffe aus dem Level von RunRequest.
func use_terms(terms: Array, fortress_tier := -1, topics: Array = []) -> void:
	_has_terms = true
	_terms = terms
	_topics = topics
	_fixed_tier = fortress_tier


## Die Festungsstufe zu den Begriffen einer Unit, gerechnet wie auf den Karten.
static func wall_tier(terms: Array) -> int:
	return int(FortressTier.term_group(terms, PlayerProgress.is_mastered,
			FortressTier.drop_of(SkillBook.bonuses()))["tier"])


## Wie viele Monster die Welle `number` (ab 1) stellt, höchstens so viele, wie die Bühne
## Plätze hat.
static func wave_size(number: int) -> int:
	@warning_ignore("integer_division")
	return mini(WAVE_SIZE + (number - 1) / WAVES_PER_EXTRA, RampartStage.SLOTS.size())


## Schaden (HP) eines Bolzens in der Welle `number` (ab 1), ohne Deckel.
static func miss_damage(number: int) -> int:
	return MISS_DAMAGE + MISS_DAMAGE_PER_WAVE * (number - 1)


# --- FightForm --------------------------------------------------------------------

func describe() -> Dictionary:
	return FightKinds.RAMPART


func fortress_tier() -> int:
	if not _has_terms:
		var level := RunRequest.level()
		use_terms(ContentRegistry.terms_of(str(level.get("book", "")), int(level.get("unit", 0))),
				-1, level.get("topics", []))
	return _fixed_tier if _fixed_tier >= 0 else wall_tier(_terms)


## Die Mauer wird in ihrer Stufe neu gebaut; gewachsen leuchtet sie golden auf.
func show_fortress(new_tier: int, grown_hp: int) -> void:
	tier = new_tier
	_stage.raise_fortress(tier)
	if grown_hp > 0:
		_flash_once(GROWN_FLASH)
		await get_tree().create_timer(GROWN_TIME, false).timeout


func start_run(bonuses: Dictionary, _carry: Dictionary) -> bool:
	fortress_tier()
	_pool = TermQuiz.questions(TermQuiz.of_topics(_terms, _topics))
	_stage.explosive = FirstPersonView.explodes_for(bonuses)
	wave = 0
	_over = false
	if _pool.is_empty():
		_prompt_hint.text = ""
		_prompt_text.text = EMPTY_TEXT
		_prompt_bubble.visible = true
		_show_cards([])
		return false
	return true


func warm_up() -> void:
	_flying = true
	fortress_tier()
	var pool := TermQuiz.questions(TermQuiz.of_topics(_terms, _topics))
	var golem := ContentRegistry.get_entry("monsters", ClozeBoss.MONSTER_ID) \
			if not ClozeBoss.choose(ContentRegistry.all("cloze"), pool).is_empty() else {}
	await _stage.warm_up(golem)


func intro_time() -> float:
	return RampartStage.FLIGHT_TIME


func expect_intro() -> void:
	_flying = true


## Beim Kampfstart die Kamerafahrt der Bühne, sonst rückt das Feld heran.
func zoom(factor: float) -> void:
	if _flying:
		var k := clampf(inverse_lerp(SceneZoom.FROM, 1.0, factor), 0.0, 1.0)
		# SceneZoom bremst kubisch; die Fahrt rechnet mit der Zeit und bremst selbst.
		_stage.fly(1.0 - pow(1.0 - k, 1.0 / 3.0))
		_flying = k < 1.0
		_stage.show_monsters(not _flying)
		if not _flying:
			# Erst jetzt steigen die Monster aus dem Boden.
			for slot: int in _slots:
				_stage.spawn(slot)
		return
	_field.pivot_offset = _field.size * 0.5
	_field.scale = Vector2(factor, factor)


## Eine gerastete Welle (`carry`) bringt ihre Zähler und gespielten Fragen mit; ihre übrigen
## Monster kommen mit neu gezogenen Fragen, keine zu einem Begriff, den sie schon hatte. War
## ihr Lückentext noch offen, kommt der Golem wieder.
func start_wave(number: int, carry: Dictionary) -> void:
	wave = number
	_wave_gen += 1
	_wave_score = int(carry.get("score", 0))
	_wave_correct = int(carry.get("correct", 0))
	_wave_missed = int(carry.get("missed", 0))
	_wave_damaged = bool(carry.get("damaged", false))
	_wave_low_hp = mini(GameState.fortress_health,
			int(carry.get("low_hp", GameState.fortress_health)))
	_played = Array(carry.get("played", [])).duplicate(true)
	_wave_xp = int(carry.get("xp", 0))
	for slot: int in _slots:
		_stage.clear(slot)
	_slots.clear()
	_stage.clear_golem()
	var resumed: Dictionary = carry.get("mini_boss", {}) if carry.get("mini_boss") is Dictionary \
			else {}
	_cloze = _plan_cloze(str(resumed.get("id", ""))) \
			if MiniBoss.due(number) and (carry.is_empty() or not resumed.is_empty()) \
			and ClozeBoss.KIND_CLOZE in RunRequest.mini_boss_kinds() else {}
	if not _cloze.is_empty():
		_start_cloze_wave(int(carry.get("total", 0)) - int(carry.get("remaining", 0)))
		return
	var used := {}
	for card in _played:
		used[str(card.get("learnable_id", ""))] = true
	_nothing_due = false
	var picks := TermQuiz.pick_wave(_ordered_pool(), used,
			int(carry.get("remaining", wave_size(wave))))
	var places := RampartStage.slots_for(picks.size())
	var done := int(carry.get("total", picks.size())) - int(carry.get("remaining", picks.size()))
	_wave_total = done + picks.size()
	GameState.wave_number = wave
	GameState.current_wave = "rampart_%d" % wave
	GameState.wave_total = _wave_total
	GameState.wave_resolved = 0
	for i in picks.size():
		var pick: Dictionary = picks[i]
		var question := TermQuiz.question(pick["term"], str(pick["direction"]), _terms, _rng)
		_slots[places[i]] = {"question": question, "tried": false, "locked": []}
		_stage.spawn(places[i])
	_last = -1
	_select(-1)
	_stage.look_home()
	# Eine fortgesetzte Welle, deren Begriffe alle schon dran waren, ist schon geschafft.
	if picks.is_empty():
		_end_wave.call_deferred()


func set_input_enabled(on: bool) -> void:
	_input_enabled = on
	_press = Vector2.INF
	_dragging = false
	_sync_next_monster()
	if _cloze_open:
		_cloze_panel.set_locked(not on)


## Ein nicht gebuchter Lückentext zählt mit allen Lücken als offen.
func open_wave() -> Dictionary:
	var remaining := _slots.size() + (_cloze["questions"] as Array).size() \
			if not _cloze.is_empty() else _slots.size()
	var open := {"correct": _wave_correct, "missed": _wave_missed, "score": _wave_score,
			"xp": _wave_xp, "damaged": _wave_damaged, "low_hp": _wave_low_hp,
			"played": _played.duplicate(),
			"remaining": remaining, "total": _wave_total}
	if not _cloze.is_empty():
		open["mini_boss"] = {"kind": ClozeBoss.KIND_CLOZE, "id": str(_cloze["cloze"].get("id", ""))}
	return open


## Die Tafel schließt ohne Buchung; ihre Lücken bleiben offen (ADR 0041, Nachtrag, Punkt 8).
func stop_wave() -> void:
	_wave_gen += 1
	_cloze_open = false
	_cloze_rows = []
	_cloze_panel.dismiss()


func is_typing() -> bool:
	return _cloze_open


func presentation() -> Dictionary:
	var look := PRESENTATION.duplicate(true)
	look["stats"]["nothing_due"] = _nothing_due
	return look


func bar_place() -> Control:
	return _bar_place


# --- Eingabe ----------------------------------------------------------------------

## Die Fragen des Pools in der Reihenfolge der Auswahl des Wellenkampfs (ADR 0018); der
## Begriff steht als Grundwort (`source`).
func _ordered_pool() -> Array:
	var candidates: Array = _pool.map(func(q: Dictionary) -> Dictionary:
		return q.merged({"source": q["term"]}))
	return WaveGenerator.ordered(candidates, PlayerProgress.state_of, {},
			int(Time.get_unix_time_from_system()))


## Ist unter `pool` (TermQuiz.questions) nichts mehr neu oder fällig? Ein leerer nie.
## `state`: learnable_id -> {} oder PlayerProgress.state_of; `now` unix.
static func nothing_due(pool: Array, state: Callable, now: int) -> bool:
	return not pool.is_empty() and pool.all(func(q: Dictionary) -> bool:
		return WaveGenerator.group_of(state.call(str(q["learnable_id"])), now) \
				== WaveGenerator.GROUP_REST)


func _process(_delta: float) -> void:
	if _slots.has(_selected):
		var head := _stage.head_point(_selected)
		if head == Vector2.INF:
			# Hinter der Kamera: die Spitze zeigt zu der Seite, auf der das Monster steht.
			var box := _prompt_bubble.get_global_rect()
			head = box.get_center() + Vector2(_stage.side_of(_selected) * box.size.x, 0.0)
		_prompt_bubble.point_at(head)


## Ein Schuss, das Ende der Welle oder des Laufs, eine Sperre des Gerüsts: kein Monster
## wählbar, die Kamera steht.
func _blocked() -> bool:
	return _busy or _over or not _input_enabled


## Ein Klick auf ein Monster wählt es, Ziehen schwenkt die Kamera.
func _on_field_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		var clicked := not button.pressed and _press != Vector2.INF and not _dragging
		_press = button.position if button.pressed else Vector2.INF
		_dragging = false
		if clicked and not _blocked():
			var slot := _stage.slot_at(button.position)
			if slot >= 0:
				_select(slot)
		_field.accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion == null or _blocked():
		return
	if not motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_press = Vector2.INF
		_dragging = false
	elif _press != Vector2.INF:
		if not _dragging and motion.position.distance_to(_press) >= DRAG_START:
			_dragging = true
		if _dragging:
			_stage.pan(motion.relative)
			_field.mouse_default_cursor_shape = Control.CURSOR_DRAG
		_field.accept_event()
		return
	_field.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND \
			if _stage.slot_at(motion.position) >= 0 else Control.CURSOR_ARROW


func _input(event: InputEvent) -> void:
	if not _input_enabled or _cloze_open or not event is InputEventKey or not event.pressed \
			or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_RIGHT or (key == KEY_TAB and not event.shift_pressed):
		_step(1)
	elif key == KEY_LEFT or (key == KEY_TAB and event.shift_pressed):
		_step(-1)
	else:
		return
	get_viewport().set_input_as_handled()


## Wählt das nächste Monster in Richtung `step`, vom gewählten oder zuletzt gewählten aus.
func _step(step: int) -> void:
	if not _blocked():
		_select(_next_slot(_selected if _selected >= 0 else _last, step))


## Der nächste besetzte Platz von `from` aus in Richtung `step`, -1 wenn keiner. Ohne `from`
## (-1) beginnt es am Rand.
func _next_slot(from: int, step: int) -> int:
	var count := RampartStage.SLOTS.size()
	if from < 0 and step < 0:
		from = count
	for i in range(1, count + 1):
		var slot := posmod(from + step * i, count)
		if _slots.has(slot):
			return slot
	return -1


func _select(slot: int) -> void:
	_selected = slot
	_stage.select(slot)
	_prompt_bubble.visible = _slots.has(slot)
	_sync_next_monster()
	if not _slots.has(slot):
		_prompt_hint.text = ""
		_prompt_text.text = ""
		_show_cards([])
		return
	_last = slot
	_stage.center_on(slot)
	var entry: Dictionary = _slots[slot]
	var question: Dictionary = entry["question"]
	_prompt_hint.text = str(ASK.get(question["direction"], ASK_DEFINITION))
	_prompt_text.text = str(question["prompt"])
	# Beschreibung und Fallbeispiel sind Sätze, kein Wort: kleiner gesetzt, damit die Blase
	# flach bleibt.
	_prompt_text.theme_type_variation = &"BubbleTitle" \
			if question["direction"] == TermQuiz.TERM_TO_DEF else &"BubbleText"
	_show_cards(question["options"], entry["locked"])
	_prompt_bubble.pop()


## Der Knopf steht da, solange kein Monster gewählt, aber eines wählbar ist.
func _sync_next_monster() -> void:
	_next_monster.visible = not _slots.has(_selected) and not _slots.is_empty() and not _blocked()


func _show_cards(options: Array, locked: Array = []) -> void:
	for i in _answers.get_child_count():
		var card := _answers.get_child(i) as Button
		card.visible = i < options.size()
		if card.visible:
			card.text = options[i]
			card.disabled = locked.has(i)


## Wählt Karte `index` für das gewählte Monster.
func choose(index: int) -> void:
	if _blocked() or not _slots.has(_selected):
		return
	var slot := _selected
	var entry: Dictionary = _slots[slot]
	var question: Dictionary = entry["question"]
	var options: Array = question["options"]
	if index < 0 or index >= options.size() or (entry["locked"] as Array).has(index):
		return
	var correct := index == int(question["answer"])
	var first: bool = not entry["tried"]
	var xp := 0
	if first:
		entry["tried"] = true
		xp = _book(question, correct, index)
	if correct:
		await _hit(slot, xp, first)
	else:
		(entry["locked"] as Array).append(index)
		Sfx.play(&"wrong_answer")
		await _miss(slot)


## Bucht den ersten Versuch: Lernstand, Punkte und Erfahrung aus t − c. Zurück kommt die
## Erfahrung; ohne `book_results` gerechnet, aber nicht gebucht. Feiern warten auf
## `ledger.settle`.
func _book(question: Dictionary, correct: bool, chosen: int) -> int:
	var id := str(question["learnable_id"])
	booked.append({"learnable_id": id, "correct": correct})
	_played.append({"ask": ASK.get(question["direction"], ASK_DEFINITION),
			"prompt": question["prompt"], "answers": [_solution_of(question)],
			"source": question["objective_line"], "learnable_id": id, "leaked": not correct})
	if correct:
		_wave_correct += 1
	else:
		_wave_missed += 1
	var mastered := PlayerProgress.is_mastered(id)
	var net := WaveGenerator.difficulty_norm(int(TermQuiz.DIFFICULTY[question["direction"]])) \
			- PlayerProgress.confidence(id)
	var xp := Experience.for_monster(clampf(0.5 + 0.5 * net, 0.0, 1.0), mastered) if correct else 0
	_wave_xp += xp
	if not book_results:
		return xp
	var receipt := ledger.book(id, correct)
	if correct:
		_wave_score += WaveGenerator.reward_of(net, mastered)
		PlayerLevel.gain(xp)
	EventBus.rampart_answered.emit(id, correct, question, chosen)
	if correct:
		ledger.celebration.hold()
		ledger.report_mastery(receipt)
		# Eine Lücke (`chosen` -1) bringt wie im Wellenkampf keine Treffer-Plakette.
		if chosen >= 0:
			ledger.report_badges(receipt)
	return xp


## Die richtige Antwort: die Karte `answer`, bei einer Lücke (`options` leer) der Begriff.
static func _solution_of(question: Dictionary) -> String:
	var options: Array = question["options"]
	var answer := int(question["answer"])
	return str(options[answer]) if answer >= 0 and answer < options.size() \
			else str(question.get("solution", ""))


## `xp` über 0 steigt am getroffenen Monster auf. Nur der erste Versuch (`first`) heilt.
func _hit(slot: int, xp: int, first: bool) -> void:
	_busy = true
	_slots.erase(slot)
	GameState.monsters_defeated += 1
	GameState.wave_resolved += 1
	if first:
		GameState.heal_for_correct()
	state_changed.emit()
	_select(-1)
	_flash_once(HIT_FLASH)
	await _stage.shoot(slot)
	if is_inside_tree():
		Sfx.play(&"monster_kill")
	if xp > 0 and is_inside_tree():
		_stage.show_xp(slot, xp)
	# Gefeiert wird nach dem Einschlag, auch das letzte Monster der Welle.
	if is_inside_tree():
		await ledger.settle()
	if _slots.is_empty() and is_inside_tree():
		var rest := maxf(LAST_XP_TIME if xp > 0 else 0.0,
				RampartStage.BLAST_SETTLE if _stage.explosive else 0.0)
		if rest > 0.0:
			await get_tree().create_timer(rest, false).timeout
	_busy = false
	if not is_inside_tree():
		return
	_sync_next_monster()
	if _slots.is_empty():
		_end_wave()


func _miss(slot: int) -> void:
	_busy = true
	_show_cards((_slots[slot]["question"] as Dictionary)["options"], _slots[slot]["locked"])
	await _stage.fire_back(slot)
	if not is_inside_tree():
		return
	Sfx.play(&"fortress_hit")
	_hurt_wall()
	state_changed.emit()
	_flash_once(MISS_FLASH)
	_busy = false
	if GameState.fortress_health <= 0:
		_lose()
	else:
		_select(slot)


func _hurt_wall() -> void:
	GameState.damage_fortress(miss_damage(wave))
	_wave_damaged = true
	_wave_low_hp = mini(_wave_low_hp, GameState.fortress_health)


func _flash_once(color: Color) -> void:
	_flash.color = color
	var tw := create_tween()
	tw.tween_property(_flash, "modulate:a", 1.0, 0.05)
	tw.tween_property(_flash, "modulate:a", 0.0, 0.35)


## Alle Monster sind gefallen. Die Plaketten der gewonnenen Welle feiern noch im Kampf.
func _end_wave() -> void:
	if book_results and ledger.wave_won(
			float(_wave_low_hp) / float(maxi(1, GameState.fortress_max_health))):
		await ledger.settle()
		if not is_inside_tree():
			return
	# Nur ein Lauf, der rasten kann, rät dazu.
	_nothing_due = RunRequest.keeps_run() and nothing_due(_pool, PlayerProgress.state_of,
			int(Time.get_unix_time_from_system()))
	_show_cards([])
	wave_finished.emit(open_wave())


func _lose() -> void:
	_over = true
	_show_cards([])
	_prompt_bubble.visible = false
	_next_monster.visible = false
	fortress_fell.emit(open_wave())


# --- Lückentext (ADR 0041, Nachtrag) ---------------------------------------------

## Der Text für diese Welle (ClozeBoss.choose über die Fragen in der Reihenfolge der Auswahl),
## je Lücke ihre Frage Beschreibung → Begriff; {} wenn keiner ganz in den Pool passt.
## `prefer`: der Text einer gerasteten Welle, solange er noch passt.
func _plan_cloze(prefer := "") -> Dictionary:
	var listing := _ordered_pool()
	var texts := ContentRegistry.all("cloze")
	var same := texts.filter(func(text: Dictionary) -> bool:
		return not prefer.is_empty() and str(text.get("id", "")) == prefer)
	var choice := ClozeBoss.choose(same, listing)
	if choice.is_empty():
		choice = ClozeBoss.choose(texts, listing, _cloze_history.shown())
	if choice.is_empty():
		return {}
	var questions: Array = []
	for i: int in choice["indices"]:
		var term: Dictionary = listing[i]["term"]
		questions.append({"learnable_id": str(listing[i]["learnable_id"]),
				"direction": TermQuiz.DEF_TO_TERM, "term_id": str(term.get("id", "")),
				"prompt": TermQuiz.prompt_of(term, TermQuiz.DEF_TO_TERM), "options": [],
				"answer": -1, "solution": TermQuiz.answer_of(term, TermQuiz.DEF_TO_TERM),
				"objective_line": TermQuiz.objective_line(term)})
	return {"cloze": choice["cloze"], "questions": questions}


## Die Welle gehört dem Golem: keine Monster, jede Lücke zählt wie eines. `done`: was eine
## gerastete Welle schon erledigt hatte.
func _start_cloze_wave(done := 0) -> void:
	_wave_total = maxi(0, done) + (_cloze["questions"] as Array).size()
	GameState.wave_number = wave
	GameState.current_wave = "rampart_%d" % wave
	GameState.wave_total = _wave_total
	GameState.wave_resolved = 0
	_last = -1
	_select(-1)
	_stage.look_home()
	_stage.prepare_golem(ContentRegistry.get_entry("monsters", ClozeBoss.MONSTER_ID))
	_announce_golem.call_deferred(_wave_gen)


## Banner und Grollen, nach MiniBoss.ANNOUNCE_LEAD kommt der Golem, läuft heran und bleibt
## stehen; dann geht die Tafel auf. `gen` bindet den Auftritt an seine Welle.
func _announce_golem(gen: int) -> void:
	_banner.play(MiniBoss.ANNOUNCE_LEAD)
	Sfx.play(&"spell_thunder_windup")
	_stage.shake()
	await get_tree().create_timer(MiniBoss.ANNOUNCE_LEAD, false).timeout
	if gen != _wave_gen or _over:
		return
	_cloze_panel.prepare(_cloze["cloze"])
	await _stage.raise_golem()
	if gen != _wave_gen or _over:
		return
	await get_tree().create_timer(ClozeBoss.STAND_BEFORE_PANEL, false).timeout
	if gen != _wave_gen or _over:
		return
	_open_cloze()


func _open_cloze() -> void:
	_cloze_open = true
	_cloze_since_ms = Time.get_ticks_msec()
	_cloze_panel.open(_cloze["cloze"])
	_cloze_panel.set_locked(not _input_enabled)


func _on_cloze_submitted(typed: Array) -> void:
	if not _cloze_open:
		return
	var cloze: Dictionary = _cloze["cloze"]
	var questions: Array = _cloze["questions"]
	_cloze_rows = ClozeBoss.judge(_evaluator, cloze.get("gaps", []), typed)
	_cloze_panel.show_result(_cloze_rows)
	var gaps: Array = []
	for i in mini(_cloze_rows.size(), questions.size()):
		gaps.append({"id": str(questions[i]["learnable_id"]), "hit": _cloze_rows[i]["hit"],
				"exact": _cloze_rows[i]["exact"]})
	if book_results:
		EventBus.cloze_submitted.emit(str(cloze.get("id", "")), gaps, typed,
				Time.get_ticks_msec() - _cloze_since_ms)


func _on_cloze_closed() -> void:
	if not _cloze_open:
		return
	_cloze_open = false
	await _book_cloze(_cloze_rows)


## Bucht jede Lücke wie den ersten Versuch an einem Monster: richtig heilt und bringt Punkte
## und Erfahrung, falsch oder leer kostet die Mauer `miss_damage`. Dann zerplatzt der Golem.
func _book_cloze(rows: Array) -> void:
	var cloze: Dictionary = _cloze["cloze"]
	var questions: Array = _cloze["questions"]
	_cloze_history.note_shown(str(cloze.get("id", "")))
	_cloze = {}
	_cloze_rows = []
	var missed := 0
	for i in questions.size():
		var hit := i < rows.size() and bool(rows[i]["hit"])
		_book(questions[i], hit, -1)
		GameState.wave_resolved += 1
		if hit:
			GameState.monsters_defeated += 1
			GameState.heal_for_correct()
		else:
			missed += 1
			_hurt_wall()
	state_changed.emit()
	if missed > 0:
		Sfx.play(&"fortress_hit")
		_flash_once(MISS_FLASH)
		_stage.shake()
	else:
		_flash_once(HIT_FLASH)
	Sfx.play(&"monster_kill")
	_stage.burst_golem()
	await ledger.settle()
	if not is_inside_tree():
		return
	if GameState.fortress_health <= 0:
		_lose()
		return
	EventBus.mini_boss_won.emit(ClozeBoss.KIND_CLOZE, missed == 0)
	await get_tree().create_timer(LAST_XP_TIME, false).timeout
	if is_inside_tree() and not _over:
		_end_wave()


## Ist der Kampf vorbei? Für Tests.
func over() -> bool:
	return _over


## Wie viele Monster stehen gerade? Für Tests.
func standing() -> int:
	return _slots.size()


## Der Lückentext der Welle, {} ohne; für Tests.
func cloze() -> Dictionary:
	return _cloze.get("cloze", {})


## Die Frage des gewählten Monsters, für Tests.
func selected_question() -> Dictionary:
	return (_slots[_selected] as Dictionary)["question"] if _slots.has(_selected) else {}


func is_locked(index: int) -> bool:
	return _slots.has(_selected) and (_slots[_selected]["locked"] as Array).has(index)
