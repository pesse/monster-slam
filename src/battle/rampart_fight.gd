extends Control
## Der Wehrgang (scenes/battle/rampart_fight.tscn, ADR 0035): Fachbegriffe als Multiple
## Choice ohne Zeitdruck. Wellen aus TermQuiz.pick_wave; gebucht wird nur der erste Versuch
## je Monster. Eine falsche Karte kostet die Mauer `miss_damage`, das Monster bleibt stehen.
## Leben und Rüstung stehen nur in GameState.
## Nach der Welle löst LeakReveal die Fragen mit Versuch auf, vor dem Abschluss.
## Karten per Maus, Ziehen schwenkt die Kamera; ←/→ und Tab wechseln das Monster, Esc führt
## hinaus.

## Monster in der ersten Welle; nach je WAVES_PER_EXTRA Wellen kommt eines dazu.
const WAVE_SIZE := 5
const WAVES_PER_EXTRA := 2
const MAX_WAVES := 6
## Schaden eines Bolzens in der ersten Welle und der Zuwachs je weiterer Welle (HP).
const MISS_DAMAGE := 10
const MISS_DAMAGE_PER_WAVE := 4
## So lange (s) bleibt das „+N XP“ des letzten Monsters frei, bevor der Abschluss aufgeht.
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
const LOST_TITLE := "Die Mauer ist gefallen"
const DONE_TITLE := "Alle Begriffe geschafft"
const WAVE_TITLE := "Welle geschafft"
## `kind` der Kampfzeit (BattleClock).
const CLOCK_KIND := "rampart"
## Aufleuchten nach einer Wahl: richtig, falsch.
const HIT_FLASH := Color(0.2, 0.85, 0.35, 0.3)
const MISS_FLASH := Color(0.9, 0.15, 0.1, 0.35)
const LEAVE_TITLE := "Wehrgang verlassen?"
const LEAVE_BODY := "Diese Welle zählt dann nicht. Was du bis zur letzten Kiste geschafft hast, bleibt."

## Ob der Kampf beim Einhängen aus RunRequest startet; aus für Tests, die `begin` rufen.
## Vor dem Einhängen setzen.
var auto_start := true
## Ob Antworten in PlayerProgress, Punkte in PlayerLevel und Gold ins Wallet gehen; aus für
## Tests. Auch die Lauf-, Wellen- und Antwortsignale kommen nur dann. Vor dem Einhängen setzen.
var book_results := true
## Was gebucht wurde: [{ learnable_id, correct }], für Tests.
var booked: Array = []

## Die Festungsstufe dieses Laufs (0..4).
var tier := 0
var wave := 0
## Platz -> { question, tried: bool, locked: Array[int] }
var _slots: Dictionary = {}
var _selected := -1
## Das zuletzt gewählte Monster dieser Welle; von dort geht es zum nächsten.
var _last := -1
## Wo die Maustaste gedrückt wurde; INF, solange sie oben ist.
var _press := Vector2.INF
var _dragging := false
var _terms: Array = []
var _pool: Array = []
var _used: Dictionary = {}
var _rng := RandomNumberGenerator.new()
## Ein Schuss fliegt; solange zählt keine Karte.
var _busy := false
var _over := false
var _wave_score := 0
var _wave_correct := 0
var _wave_missed := 0
## Ob die Mauer in dieser Welle Schaden nahm, auch von einem späteren Versuch.
var _wave_damaged := false
## Die Fragen dieser Welle mit einem Versuch, als Karten der Auflösung (LeakReveal.play).
var _played: Array = []
## Verdiente Erfahrung dieser Welle und das Level an ihrem Anfang, für den Abschluss.
var _wave_xp := 0
var _level_at_start := 1
var _saved_on_exit := false
## Zwischen `run_started` und `run_ended`.
var _reported := false
var _last_won := false
var _warming := false
var _battle_clock := BattleClock.new()

@onready var _stage: RampartStage = %Stage
@onready var _scene_zoom: SceneZoom = $SceneZoom
@onready var _flash: ColorRect = %Flash
@onready var _leave_button: Button = %LeaveButton
@onready var _leave_confirm: ConfirmDialog = %LeaveConfirm
@onready var _hud: Control = %HUD
@onready var _prompt_bubble: SpeechBubble = %PromptBubble
@onready var _prompt_hint: Label = %PromptHint
@onready var _prompt_text: Label = %PromptText
@onready var _next_monster: Button = %NextMonster
@onready var _answers: GridContainer = %Answers
@onready var _leak_reveal: Control = %LeakReveal
@onready var _wave_end: Control = %WaveEnd
@onready var _end_title: Label = %EndTitle
@onready var _end_summary: Label = %EndSummary
@onready var _end_xp: Label = %EndXp
@onready var _end_level: Label = %EndLevel
@onready var _chest_row: Control = %ChestRow
@onready var _chest: TreasureChest = %Chest
@onready var _reward_line: Label = %RewardLine
@onready var _next_button: Button = %NextButton


func _ready() -> void:
	_rng.randomize()
	SettingsOverlay.attach(self, func() -> bool: return not (_warming or _scene_zoom.is_running()), true)
	_leave_button.pressed.connect(_ask_leave)
	_leave_confirm.confirmed.connect(_leave)
	_leave_confirm.cancelled.connect(_battle_clock.hold.bind(false))
	_next_button.pressed.connect(_on_next)
	_next_monster.pressed.connect(_step.bind(1))
	_chest.opened.connect(_on_chest_opened)
	for i in _answers.get_child_count():
		(_answers.get_child(i) as Button).pressed.connect(choose.bind(i))
	_battle_clock.kind = CLOCK_KIND
	_battle_clock.emit_events = book_results
	add_child(_battle_clock)
	SaveCoordinator.hold()
	_stage.setup(BattleTheme.for_level(RunRequest.theme_level()))
	if auto_start:
		_battle_clock.hold(true)
		var level := RunRequest.level()
		begin(ContentRegistry.terms_of(str(level.get("book", "")), int(level.get("unit", 0))),
				-1, level.get("topics", []))
		_scene_zoom.hold()
		_warming = true
		AchievementToast.warm_up(FxWarmup.GLYPHS)
		await _stage.warm_up()
		AchievementToast.cool_down()
		_warming = false
		if not is_inside_tree():
			return
		_battle_clock.hold(false)
		_scene_zoom.reveal(func(k: float) -> void: _scale_to(lerpf(SceneZoom.FROM, 1.0, k)))


func _exit_tree() -> void:
	if not _saved_on_exit:
		SaveCoordinator.discard_uncommitted()
	# Die Uhr hat als Kind schon gemeldet, die Sitzung endet hier: beides bleibt auch von
	# einer abgebrochenen Welle.
	_report_end()
	_commit("run_end" if _saved_on_exit else "run_abort")
	SaveCoordinator.release()


## Startet den Kampf über den Begriffen einer Unit (wie ContentRegistry.terms_of); gefragt
## werden die der Themen `topics`, leer alle. Falsche Karten kommen aus der ganzen Unit, die
## Stufe auch; `fortress_tier` unter 0 nimmt sie aus dem Lernstand (wall_tier).
func begin(terms: Array, fortress_tier := -1, topics: Array = []) -> void:
	_terms = terms
	_pool = TermQuiz.questions(TermQuiz.of_topics(terms, topics))
	_used.clear()
	tier = fortress_tier if fortress_tier >= 0 else wall_tier(terms)
	_stage.raise_fortress(tier)
	GameState.reset()
	var bonuses := SkillBook.bonuses().duplicate()
	bonuses["max_health"] = int(bonuses.get("max_health", 0)) + FortressTier.health_bonus(tier)
	GameState.apply_skills(bonuses)
	_stage.explosive = FirstPersonView.explodes_for(bonuses)
	wave = 0
	_over = false
	_last_won = false
	_hud.refresh()
	if _pool.is_empty():
		_prompt_hint.text = ""
		_prompt_text.text = EMPTY_TEXT
		_show_cards([])
		return
	if book_results:
		_reported = true
		EventBus.run_started.emit(FightKinds.RAMPART)
	_start_wave()


## Die Festungsstufe zu den Begriffen einer Unit, gerechnet wie auf den Karten.
static func wall_tier(terms: Array) -> int:
	return int(FortressTier.term_group(terms, PlayerProgress.is_mastered,
			FortressTier.drop_of(SkillBook.bonuses()))["tier"])


## Wie viele Monster die Welle `number` (ab 1) stellt, so viele Plätze die Bühne hat.
static func wave_size(number: int) -> int:
	@warning_ignore("integer_division")
	return mini(WAVE_SIZE + (number - 1) / WAVES_PER_EXTRA, RampartStage.SLOTS.size())


## Schaden (HP) eines Bolzens in der Welle `number` (ab 1).
static func miss_damage(number: int) -> int:
	return MISS_DAMAGE + MISS_DAMAGE_PER_WAVE * (number - 1)


func _start_wave() -> void:
	wave += 1
	_wave_score = 0
	_wave_correct = 0
	_wave_missed = 0
	_wave_damaged = false
	_played.clear()
	_wave_xp = 0
	_level_at_start = PlayerLevel.level
	_wave_end.visible = false
	var picks := TermQuiz.pick_wave(_pool, _used, wave_size(wave), _confidence, _rng)
	var places := RampartStage.slots_for(picks.size())
	GameState.wave_number = wave
	GameState.current_wave = "rampart_%d" % wave
	GameState.wave_total = picks.size()
	GameState.wave_resolved = 0
	if _reported:
		EventBus.wave_started.emit(GameState.current_wave)
	else:
		# Was GameState sonst bei `wave_started` tut.
		GameState.regen_armor()
	_hud.refresh()
	for i in picks.size():
		var pick: Dictionary = picks[i]
		_used[str(pick["learnable_id"])] = true
		var question := TermQuiz.question(pick["term"], str(pick["direction"]), _terms, _rng)
		_slots[places[i]] = {"question": question, "tried": false, "locked": []}
		_stage.spawn(places[i])
	_last = -1
	_select(-1)
	_stage.look_home()
	_battle_clock.start()


## Die Sicherheit 0..1 einer Frage, -1 für noch nie gesehen (TermQuiz.pick_wave).
func _confidence(learnable_id: String) -> float:
	return PlayerProgress.confidence(learnable_id) if PlayerProgress.has_seen(learnable_id) \
			else -1.0


func _process(_delta: float) -> void:
	if _slots.has(_selected):
		var head := _stage.head_point(_selected)
		if head == Vector2.INF:
			# Hinter der Kamera: die Spitze zeigt zu der Seite, auf der das Monster steht.
			var box := _prompt_bubble.get_global_rect()
			head = box.get_center() + Vector2(_stage.side_of(_selected) * box.size.x, 0.0)
		_prompt_bubble.point_at(head)


## Ein Schuss, die Auflösung, das Ende der Welle oder des Laufs: kein Monster wählbar, die Kamera steht.
func _blocked() -> bool:
	return _busy or _over or _leak_reveal.visible or _wave_end.visible


## Ein Klick auf ein Monster wählt es, Ziehen schwenkt die Kamera.
func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		var clicked := not button.pressed and _press != Vector2.INF and not _dragging
		_press = button.position if button.pressed else Vector2.INF
		_dragging = false
		if clicked and not _blocked():
			var slot := _stage.slot_at(button.position)
			if slot >= 0:
				_select(slot)
		accept_event()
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
			mouse_default_cursor_shape = CURSOR_DRAG
		accept_event()
		return
	mouse_default_cursor_shape = CURSOR_POINTING_HAND \
			if _stage.slot_at(motion.position) >= 0 else CURSOR_ARROW


func _input(event: InputEvent) -> void:
	if _leave_confirm.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_ask_leave()
		return
	if _leak_reveal.visible or _wave_end.visible or not event is InputEventKey or not event.pressed or event.echo:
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
	if _busy or _over or not _slots.has(_selected):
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
		xp = _book(question, correct)
	if correct:
		await _hit(slot, xp, first)
	else:
		(entry["locked"] as Array).append(index)
		Sfx.play(&"wrong_answer")
		await _miss(slot)


## Bucht den ersten Versuch: Lernstand, Punkte und Erfahrung aus t − c. Zurück kommt die
## Erfahrung; ohne `book_results` gerechnet, aber nicht gebucht.
func _book(question: Dictionary, correct: bool) -> int:
	var id := str(question["learnable_id"])
	booked.append({"learnable_id": id, "correct": correct})
	_played.append({"ask": ASK.get(question["direction"], ASK_DEFINITION),
			"prompt": question["prompt"], "answers": [question["options"][question["answer"]]],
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
	PlayerProgress.record(id, correct)
	if correct:
		_wave_score += WaveGenerator.reward_of(net, mastered)
		PlayerLevel.gain(xp)
	EventBus.rampart_answered.emit(id, correct)
	return xp


## `xp` über 0 steigt am getroffenen Monster auf. Nur der erste Versuch (`first`) heilt.
func _hit(slot: int, xp: int, first: bool) -> void:
	_busy = true
	_slots.erase(slot)
	GameState.monsters_defeated += 1
	GameState.wave_resolved += 1
	if first:
		GameState.heal_for_correct()
	_hud.refresh()
	_select(-1)
	_flash_once(HIT_FLASH)
	await _stage.shoot(slot)
	if is_inside_tree():
		Sfx.play(&"monster_kill")
	if xp > 0 and is_inside_tree():
		_stage.show_xp(slot, xp)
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
	GameState.damage_fortress(miss_damage(wave))
	_wave_damaged = true
	_hud.refresh()
	_flash_once(MISS_FLASH)
	_busy = false
	if GameState.fortress_health <= 0:
		_lose()
	else:
		_select(slot)


func _flash_once(color: Color) -> void:
	_flash.color = color
	var tw := create_tween()
	tw.tween_property(_flash, "modulate:a", 1.0, 0.05)
	tw.tween_property(_flash, "modulate:a", 0.0, 0.35)


func _remaining() -> int:
	return _pool.filter(func(q): return not _used.has(str(q["learnable_id"]))).size()


## Gespeichert wird vor der Auflösung: wer darin hinausgeht, behält die Welle.
func _end_wave() -> void:
	var last := wave >= MAX_WAVES or _remaining() == 0
	_over = last
	_battle_clock.stop()
	_report_wave(true)
	if last:
		_report_end()
	_commit("run_end" if last else "wave_end")
	Sfx.play(&"wave_cleared")
	_end_title.text = DONE_TITLE if _remaining() == 0 else WAVE_TITLE
	_end_summary.text = "%d von %d beim ersten Versuch richtig · %d Punkte" % [
			_wave_correct, _wave_correct + _wave_missed, _wave_score]
	_show_experience()
	_next_button.text = "Zurück zur Karte" if last else "Nächste Welle"
	var reward := ChestReward.for_wave(_wave_score, _wave_correct, _wave_missed)
	var gold := int(reward["gold"])
	_chest_row.visible = gold > 0
	_next_button.disabled = gold > 0
	if gold > 0:
		_reward_line.text = "%s · 2 Sekunden auf die Kiste drücken" % reward["name"]
	else:
		var consolation := int(reward["consolation"])
		_reward_line.text = "Keine Kiste · %d Trostgold" % consolation
		if book_results and consolation > 0:
			Wallet.earn(consolation)
			_commit("chest")
	_show_cards([])
	await _leak_reveal.play(_played)
	if gold > 0:
		_chest.present(int(reward["tier"]), gold)
	_wave_end.visible = true


func _on_chest_opened(gold: int) -> void:
	if book_results:
		Wallet.earn(gold, true)
		_commit("chest")
	_reward_line.text = "+%d Gold" % gold
	_next_button.disabled = false
	_next_button.grab_focus()


func _lose() -> void:
	_over = true
	_battle_clock.stop()
	_report_wave(false)
	_report_end()
	_commit("run_end")
	Sfx.play(&"fortress_destroyed")
	_end_title.text = LOST_TITLE
	_end_summary.text = "Welle %d · %d Begriffe noch offen" % [wave, _remaining() + _slots.size()]
	_show_experience()
	_chest_row.visible = false
	_reward_line.text = ""
	_next_button.text = "Zurück zur Karte"
	_next_button.disabled = false
	_show_cards([])
	_prompt_bubble.visible = false
	await _leak_reveal.play(_played)
	_wave_end.visible = true


## Die Erfahrung der Welle im Abschluss, wie in wave_stats.gd: Zuwachs, Stand im Level, bei
## einem Aufstieg die offenen Skillpunkte.
func _show_experience() -> void:
	var progress := PlayerLevel.progress()
	var level := int(progress["level"])
	_end_xp.text = "+%d XP · Level %d, %d / %d XP bis Level %d" % [_wave_xp, level,
			int(progress["xp_in_level"]), int(progress["xp_for_level_up"]), level + 1]
	_end_level.visible = level > _level_at_start
	_end_level.text = "⭐ Level %d erreicht · %s" % [level,
			ProfileBadge.points_text(SkillBook.available(), SkillBook.unlimited_points)]


## Eine gewonnene Welle meldet sich mit `wave_cleared`, eine verlorene erst mit dem Laufende.
func _report_wave(won: bool) -> void:
	_last_won = won
	if _reported and won:
		EventBus.wave_cleared.emit(GameState.current_wave, FightKinds.RAMPART.merged({
			"fortress_health": GameState.fortress_health, "damaged": _wave_damaged,
			"correct": _wave_correct, "missed": _wave_missed}))


## Meldet das Ende des Laufs, einmal.
func _report_end() -> void:
	if _reported:
		_reported = false
		EventBus.run_ended.emit(FightKinds.RAMPART.merged(
				{"wave_reached": wave, "last_wave_won": _last_won}))


func _commit(reason: String) -> void:
	if book_results:
		SaveCoordinator.commit(reason)
	_saved_on_exit = true


func _on_next() -> void:
	if _over:
		_leave()
	else:
		_saved_on_exit = false
		_last_won = false
		_start_wave()


func _scale_to(factor: float) -> void:
	pivot_offset = size * 0.5
	scale = Vector2(factor, factor)


## Hinaus, nach Rückfrage, wenn die laufende Welle schon gebucht hat.
func _ask_leave() -> void:
	if _saved_on_exit or _over or _wave_correct + _wave_missed == 0:
		_leave()
	else:
		_battle_clock.hold(true)
		_leave_confirm.ask(LEAVE_TITLE, LEAVE_BODY, "Verlassen", "Weiterspielen")


func _leave() -> void:
	if _scene_zoom.is_running() or _warming:
		return
	_battle_clock.stop()
	MapSelection.zoom_out = RunRequest.is_level()
	_scene_zoom.cover(func(k: float) -> void: _scale_to(lerpf(1.0, SceneZoom.FROM, k)))
	await _scene_zoom.finished
	get_tree().change_scene_to_file(RunRequest.return_scene())


## Ist der Kampf vorbei? Für Tests.
func over() -> bool:
	return _over


## Wie viele Monster stehen gerade? Für Tests.
func standing() -> int:
	return _slots.size()


## Die Frage des gewählten Monsters, für Tests.
func selected_question() -> Dictionary:
	return (_slots[_selected] as Dictionary)["question"] if _slots.has(_selected) else {}


func is_locked(index: int) -> bool:
	return _slots.has(_selected) and (_slots[_selected]["locked"] as Array).has(index)
