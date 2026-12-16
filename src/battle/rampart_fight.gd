extends Control
## Der Wehrgang (scenes/battle/rampart_fight.tscn, ADR 0035): Fachbegriffe als Multiple
## Choice ohne Zeitdruck. Wellen aus TermQuiz.pick_wave; gebucht wird nur der erste Versuch
## je Monster. Eine falsche Karte kostet die Mauer MISS_DAMAGE, das Monster bleibt stehen.
## Karten per Maus; ←/→ und Tab wechseln das Monster, Esc führt hinaus.

## Monster je Welle; höchstens so viele, wie die Bühne Plätze hat.
const WAVE_SIZE := 5
const MAX_WAVES := 6
## Schaden eines Bolzens (HP).
const MISS_DAMAGE := 10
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
## Aufleuchten nach einer Wahl: richtig, falsch.
const HIT_FLASH := Color(0.2, 0.85, 0.35, 0.3)
const MISS_FLASH := Color(0.9, 0.15, 0.1, 0.35)
const LEAVE_TITLE := "Wehrgang verlassen?"
const LEAVE_BODY := "Diese Welle zählt dann nicht. Was du bis zur letzten Kiste geschafft hast, bleibt."

## Ob der Kampf beim Einhängen aus RunRequest startet; aus für Tests, die `begin` rufen.
## Vor dem Einhängen setzen.
var auto_start := true
## Ob Antworten in PlayerProgress, Punkte in PlayerLevel und Gold ins Wallet gehen; aus für
## Tests. Vor dem Einhängen setzen.
var book_results := true
## Was gebucht wurde: [{ learnable_id, correct }], für Tests.
var booked: Array = []

var hp := 0
var max_hp := 0
## Die Festungsstufe dieses Laufs (0..4).
var tier := 0
var wave := 0
## Platz -> { question, tried: bool, locked: Array[int] }
var _slots: Dictionary = {}
var _selected := -1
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
var _saved_on_exit := false
var _warming := false

@onready var _stage: RampartStage = %Stage
@onready var _scene_zoom: SceneZoom = $SceneZoom
@onready var _flash: ColorRect = %Flash
@onready var _leave_button: Button = %LeaveButton
@onready var _leave_confirm: ConfirmDialog = %LeaveConfirm
@onready var _hud: Control = %HUD
@onready var _prompt_bubble: SpeechBubble = %PromptBubble
@onready var _prompt_hint: Label = %PromptHint
@onready var _prompt_text: Label = %PromptText
@onready var _answers: GridContainer = %Answers
@onready var _wave_end: Control = %WaveEnd
@onready var _end_title: Label = %EndTitle
@onready var _end_summary: Label = %EndSummary
@onready var _chest_row: Control = %ChestRow
@onready var _chest: TreasureChest = %Chest
@onready var _reward_line: Label = %RewardLine
@onready var _next_button: Button = %NextButton


func _ready() -> void:
	_rng.randomize()
	_leave_button.pressed.connect(_ask_leave)
	_leave_confirm.confirmed.connect(_leave)
	_next_button.pressed.connect(_on_next)
	_chest.opened.connect(_on_chest_opened)
	for i in _answers.get_child_count():
		(_answers.get_child(i) as Button).pressed.connect(choose.bind(i))
	SaveCoordinator.hold()
	_stage.setup(BattleTheme.for_level(RunRequest.theme_level()))
	if auto_start:
		var level := RunRequest.level()
		begin(ContentRegistry.terms_of(str(level.get("book", "")), int(level.get("unit", 0))),
				-1, level.get("topics", []))
		_scene_zoom.hold()
		_warming = true
		await _stage.warm_up()
		_warming = false
		if not is_inside_tree():
			return
		_scene_zoom.reveal(func(k: float) -> void: _scale_to(lerpf(SceneZoom.FROM, 1.0, k)))


func _exit_tree() -> void:
	if not _saved_on_exit:
		SaveCoordinator.discard_uncommitted()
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
	bonuses.erase("fortress_armor")
	GameState.apply_skills(bonuses)
	max_hp = GameState.fortress_max_health
	hp = max_hp
	wave = 0
	_over = false
	_sync_hud()
	if _pool.is_empty():
		_prompt_hint.text = ""
		_prompt_text.text = EMPTY_TEXT
		_show_cards([])
		return
	_start_wave()


## Die Festungsstufe zu den Begriffen einer Unit (TermQuiz.counts, Schwellen von FortressTier).
static func wall_tier(terms: Array) -> int:
	var counts := TermQuiz.counts(terms, PlayerProgress.is_mastered)
	return FortressTier.tier_for(int(counts["done"]), int(counts["total"]),
			FortressTier.drop_of(SkillBook.bonuses()))


func _start_wave() -> void:
	wave += 1
	_wave_score = 0
	_wave_correct = 0
	_wave_missed = 0
	_wave_end.visible = false
	var picks := TermQuiz.pick_wave(_pool, _used, mini(WAVE_SIZE, RampartStage.SLOTS.size()),
			_confidence, _rng)
	GameState.wave_number = wave
	GameState.wave_total = picks.size()
	GameState.wave_resolved = 0
	_sync_hud()
	for i in picks.size():
		var pick: Dictionary = picks[i]
		_used[str(pick["learnable_id"])] = true
		var question := TermQuiz.question(pick["term"], str(pick["direction"]), _terms, _rng)
		_slots[i] = {"question": question, "tried": false, "locked": []}
		_stage.spawn(i)
	_select(-1)


## Die Sicherheit 0..1 einer Frage, -1 für noch nie gesehen (TermQuiz.pick_wave).
func _confidence(learnable_id: String) -> float:
	return PlayerProgress.confidence(learnable_id) if PlayerProgress.has_seen(learnable_id) \
			else -1.0


func _process(_delta: float) -> void:
	if _slots.has(_selected):
		var head := _stage.head_point(_selected)
		if head != Vector2.INF:
			_prompt_bubble.point_at(head)


## Ein Klick auf ein Monster wählt es.
func _gui_input(event: InputEvent) -> void:
	if _busy or _over or _wave_end.visible or not event is InputEventMouse:
		return
	var slot := _stage.slot_at((event as InputEventMouse).position)
	if event is InputEventMouseMotion:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if slot >= 0 else CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT and slot >= 0:
		_select(slot)
		accept_event()


func _input(event: InputEvent) -> void:
	if _leave_confirm.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_ask_leave()
		return
	if _wave_end.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_RIGHT or (key == KEY_TAB and not event.shift_pressed):
		_select(_next_slot(_selected, 1))
	elif key == KEY_LEFT or (key == KEY_TAB and event.shift_pressed):
		_select(_next_slot(_selected, -1))
	else:
		return
	get_viewport().set_input_as_handled()


## Der nächste besetzte Platz von `from` aus in Richtung `step`, -1 wenn keiner.
func _next_slot(from: int, step: int) -> int:
	var count := RampartStage.SLOTS.size()
	for i in range(1, count + 1):
		var slot := posmod(from + step * i, count)
		if _slots.has(slot):
			return slot
	return -1


func _select(slot: int) -> void:
	_selected = slot
	_stage.select(slot)
	_prompt_bubble.visible = _slots.has(slot)
	if not _slots.has(slot):
		_prompt_hint.text = ""
		_prompt_text.text = ""
		_show_cards([])
		return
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
	if not entry["tried"]:
		entry["tried"] = true
		_book(question, correct)
	if correct:
		await _hit(slot)
	else:
		(entry["locked"] as Array).append(index)
		Sfx.play(&"wrong_answer")
		await _miss(slot)


## Bucht den ersten Versuch: Lernstand, Punkte und Erfahrung aus t − c.
func _book(question: Dictionary, correct: bool) -> void:
	var id := str(question["learnable_id"])
	booked.append({"learnable_id": id, "correct": correct})
	if correct:
		_wave_correct += 1
	else:
		_wave_missed += 1
	if not book_results:
		return
	var mastered := PlayerProgress.is_mastered(id)
	var net := WaveGenerator.difficulty_norm(int(TermQuiz.DIFFICULTY[question["direction"]])) \
			- PlayerProgress.confidence(id)
	PlayerProgress.record(id, correct)
	if correct:
		_wave_score += WaveGenerator.reward_of(net, mastered)
		PlayerLevel.gain(Experience.for_monster(clampf(0.5 + 0.5 * net, 0.0, 1.0), mastered))


func _hit(slot: int) -> void:
	_busy = true
	_slots.erase(slot)
	GameState.monsters_defeated += 1
	GameState.wave_resolved += 1
	_sync_hud()
	_select(-1)
	_flash_once(HIT_FLASH)
	await _stage.shoot(slot)
	_busy = false
	if not is_inside_tree():
		return
	Sfx.play(&"monster_kill")
	if _slots.is_empty():
		_end_wave()


func _miss(slot: int) -> void:
	_busy = true
	hp = maxi(0, hp - MISS_DAMAGE)
	_show_cards((_slots[slot]["question"] as Dictionary)["options"], _slots[slot]["locked"])
	await _stage.fire_back(slot)
	if not is_inside_tree():
		return
	Sfx.play(&"fortress_hit")
	_sync_hud()
	_flash_once(MISS_FLASH)
	_busy = false
	if hp <= 0:
		_lose()
	else:
		_select(slot)


func _flash_once(color: Color) -> void:
	_flash.color = color
	var tw := create_tween()
	tw.tween_property(_flash, "modulate:a", 1.0, 0.05)
	tw.tween_property(_flash, "modulate:a", 0.0, 0.35)


func _sync_hud() -> void:
	GameState.fortress_health = hp
	_hud.refresh()


func _remaining() -> int:
	return _pool.filter(func(q): return not _used.has(str(q["learnable_id"]))).size()


func _end_wave() -> void:
	var last := wave >= MAX_WAVES or _remaining() == 0
	_over = last
	_commit("run_end" if last else "wave_end")
	Sfx.play(&"wave_cleared")
	_end_title.text = DONE_TITLE if _remaining() == 0 else WAVE_TITLE
	_end_summary.text = "%d von %d beim ersten Versuch richtig · %d Punkte" % [
			_wave_correct, _wave_correct + _wave_missed, _wave_score]
	_next_button.text = "Zurück zur Karte" if last else "Nächste Welle"
	var reward := ChestReward.for_wave(_wave_score, _wave_correct, _wave_missed)
	var gold := int(reward["gold"])
	_chest_row.visible = gold > 0
	_next_button.disabled = gold > 0
	if gold > 0:
		_chest.present(int(reward["tier"]), gold)
		_reward_line.text = "%s · 2 Sekunden auf die Kiste drücken" % reward["name"]
	else:
		var consolation := int(reward["consolation"])
		_reward_line.text = "Keine Kiste · %d Trostgold" % consolation
		if book_results and consolation > 0:
			Wallet.earn(consolation)
			_commit("chest")
	_show_cards([])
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
	_commit("run_end")
	Sfx.play(&"fortress_destroyed")
	_end_title.text = LOST_TITLE
	_end_summary.text = "Welle %d · %d Begriffe noch offen" % [wave, _remaining() + _slots.size()]
	_chest_row.visible = false
	_reward_line.text = ""
	_next_button.text = "Zurück zur Karte"
	_next_button.disabled = false
	_show_cards([])
	_wave_end.visible = true


func _commit(reason: String) -> void:
	if book_results:
		SaveCoordinator.commit(reason)
	_saved_on_exit = true


func _on_next() -> void:
	if _over:
		_leave()
	else:
		_saved_on_exit = false
		_start_wave()


func _scale_to(factor: float) -> void:
	pivot_offset = size * 0.5
	scale = Vector2(factor, factor)


## Hinaus, nach Rückfrage, wenn die laufende Welle schon gebucht hat.
func _ask_leave() -> void:
	if _saved_on_exit or _over or _wave_correct + _wave_missed == 0:
		_leave()
	else:
		_leave_confirm.ask(LEAVE_TITLE, LEAVE_BODY, "Verlassen", "Weiterspielen")


func _leave() -> void:
	if _scene_zoom.is_running() or _warming:
		return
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
