class_name Fight
extends Node
## Das Gerüst eines Laufs (scenes/battle/fight.tscn, ADR 0040): Start hinter dem Schleier,
## Wellengrenze mit Speichern, Festungsausbau, Auflösung und Abschluss, Rasten und
## Fortsetzen (ADR 0020) und die Lauf- und Wellensignale; Pause, Einstellungen und Verlassen
## über `FightFrame`. Die Form
## (`FightForm`, aus `RunRequest.form_scene`) ist ein Kind und führt ihre Wellen; sie meldet
## sich mit Signalen. Ihre Beiträge hängen in Plätzen.

## Rückfrage beim Verlassen mitten in einer Welle, die schon gebucht hat.
const LEAVE_TITLE := "Kampf verlassen?"
const LEAVE_BODY := "Diese Welle zählt dann nicht. Was du bis zur letzten Kiste geschafft hast, bleibt."
## Rückfrage mit Esc mitten in der Welle eines Laufs, der rasten kann: Welle, übrige Monster.
const REST_TITLE := "Rasten?"
const REST_BODY := "Dein Lauf wird gespeichert (Welle %d). Setzt du ihn auf der Karte fort, geht die Welle mit den übrigen %d Monstern weiter."
## Felder des Stands (RunSave.build), die die Form über den Lauf trägt (`FightForm.run_carry`).
const RUN_CARRY_FIELDS := ["difficulty"]
## Ergebnisfelder der Form (`FightForm.open_wave`), die der Stand unter eigenem Namen führt;
## jedes andere Feld legt er unverändert ab.
const RESULT_FIELDS := ["remaining", "total", "correct", "missed", "score", "xp", "damaged",
		"played"]
## Felder der angefangenen Welle im Stand, die das Gerüst schreibt (`_saved_wave`).
const SAVED_FIELDS := ["remaining", "total", "correct", "leaked", "score_gained", "xp", "played",
		"level_at_start", "fortress_tier"]
## Hinweis in der Pause, die ein Stocken des Spiels auslöst (FreezeWatch).
const STALL_NOTE := "Das Spiel hat gestockt – weiter, wenn du bereit bist."
## `BattleClock.kind` je `kind` der Form, wo die Namen abweichen.
const CLOCK_KINDS := {"waves": "wave"}
## Anteil des Vorwärmens für die Partikel der Feiern; den Rest hat die Form.
const PARTICLE_SHARE := 0.8
## Bis hier reicht das Vorwärmen des Kampfs, wenn danach noch eine Cutscene vorbereitet wird.
const CUTSCENE_FROM := 0.6

## Die Form dieses Laufs; vor dem Einhängen setzen, sonst kommt sie aus RunRequest.
var form: FightForm
## Ob der Lauf beim Einhängen beginnt; aus für Tests und Werkbank, die `begin` rufen.
## Vor dem Einhängen setzen.
var auto_start := true
## Ob Lauf- und Wellensignale kommen, gespeichert und Gold gebucht wird; aus für Tests.
## Vor dem Einhängen setzen.
var book_results := true
## Bietet die Pause „Rasten“ an? In jeder Welle eines Laufs, der rasten kann, solange
## noch Monster kommen; anders als Esc auch in der ersten.
func _rests_from_pause() -> bool:
	return _may_rest() and _in_wave and not _over \
			and int(form.open_wave().get("remaining", 0)) > 0


func _on_pause_rest() -> void:
	if _rests_from_pause():
		_rest_in_wave()


## Das Profil des Rastplatzes (RunSave); leer heißt das aktive. Für Tests.
var profile := ""

## Die Welle, die läuft oder zuletzt lief (ab 1).
var wave := 0
var _tier := 0
## Zwischen `start_wave` und dem Ergebnis der Form.
var _in_wave := false
var _over := false
var _last_won := false
var _level_at_start := 1
## Das Ergebnis der letzten Welle, für den Rückblick aus dem Abschluss.
var _last_result: Dictionary = {}
var _saved_on_exit := false
## Zwischen `run_started` und `run_ended`.
var _reported := false
## Setzt dieser Lauf einen gerasteten fort (RunRequest.take_resume)?
var _resumed := false
## Beginn des Laufs (SessionLog `started_at`), bei einem fortgesetzten der des ersten Teils.
var _run_started_at := 0
## Ist die offene Rückfrage „Rasten?“ (sonst „Kampf verlassen?“)?
var _asking_rest := false
var _battle_clock := BattleClock.new()
var _ledger: AnswerLedger

## Pause, Einstellungen, Rückfrage und Verlassen.
@onready var frame: FightFrame = %Frame

@onready var _hud: Control = %HUD
@onready var _header_slot: HBoxContainer = %HeaderSlot
@onready var _input_bar: HBoxContainer = %InputBar
@onready var _bar_slot: HBoxContainer = %BarSlot
@onready var _stats: PanelContainer = %WaveStats
@onready var _leak_reveal: Control = %LeakReveal
@onready var _celebration: MasteryCelebration = %MasteryCelebration


func _ready() -> void:
	if form == null:
		form = (load(RunRequest.form_scene()) as PackedScene).instantiate() as FightForm
	_ledger = AnswerLedger.new(_celebration)
	SaveCoordinator.register(_ledger.badges)
	form.ledger = _ledger
	# Vor den Hörern der Form: nach der letzten Feier läuft der Baum für sie schon wieder.
	_celebration.started.connect(func(_ms: int) -> void: get_tree().paused = true)
	_celebration.finished.connect(func() -> void: get_tree().paused = false)
	add_child(form)
	move_child(form, 0)
	form.wave_finished.connect(_on_wave_finished)
	form.fortress_fell.connect(_on_fortress_fell)
	form.state_changed.connect(_hud.refresh)
	EventBus.frame_stalled.connect(_on_frame_stalled)
	_fill_slots()
	_apply_presentation(form.presentation())
	frame.bind(self, _battle_clock, _is_busy, form.is_typing, form.set_input_enabled,
			form.zoom)
	frame.intro_time = form.intro_time()
	if auto_start and frame.intro_time > 0.0:
		form.expect_intro()
	frame.leave_requested.connect(_ask_leave)
	frame.may_rest = _rests_from_pause
	frame.rest_requested.connect(_on_pause_rest)
	frame.confirmed.connect(_on_leave_confirmed)
	frame.leaving.connect(_on_leaving)
	_stats.next_wave_requested.connect(_on_next_wave)
	_stats.back_to_menu_requested.connect(_on_back_to_menu)
	_stats.review_requested.connect(_on_review)
	_stats.shop_requested.connect(_on_shop)
	_stats.reward_collected.connect(_on_reward)
	_stats.consolation_collected.connect(_on_consolation)
	_battle_clock.kind = str(CLOCK_KINDS.get(str(form.describe()["kind"]),
			form.describe()["kind"]))
	_battle_clock.emit_events = book_results
	add_child(_battle_clock)
	_show_bar(false)
	SaveCoordinator.hold()
	if not auto_start:
		return
	begin()
	frame.open(_warm_up)


func _warm_up() -> void:
	var level := RunRequest.level() if book_results and RunRequest.is_level() else {}
	var book := str(level.get("book", ""))
	var unit := int(level.get("unit", 0))
	var cutscene := not level.is_empty() and UnitCutscene.may_come(book, unit)
	var top := CUTSCENE_FROM if cutscene else 1.0
	_celebration.warm_up(FxWarmup.GLYPHS)
	FxWarmup.span = Vector2(0.0, PARTICLE_SHARE * top)
	await ShaderSteps.emit(_hud.level_flare.particles() + _celebration.particles(), FxWarmup.report)
	FxWarmup.span = Vector2(PARTICLE_SHARE * top, top)
	if is_inside_tree():
		await form.warm_up()
	FxWarmup.span = Vector2(top, 1.0) if cutscene else Vector2(0.0, 1.0)
	if not is_inside_tree():
		return
	_celebration.cool_down()
	_hud.level_flare.cool_down()
	if cutscene:
		await CutscenePlayer.prepare(self, book, unit, FxWarmup.report)
		FxWarmup.span = Vector2(0.0, 1.0)


## Eine Feier hält den Baum selbst an und gibt ihn wieder frei, wie manches in der Form.
func _is_busy() -> bool:
	return _celebration.is_busy() or form.is_busy()


func _exit_tree() -> void:
	get_tree().paused = false
	if not _saved_on_exit:
		SaveCoordinator.discard_uncommitted()
	# Die Uhr hat als Kind schon gemeldet, die Sitzung endet hier: beides bleibt auch von
	# einer abgebrochenen Welle.
	_report_end()
	_commit("run_end" if _saved_on_exit else "run_abort")
	SaveCoordinator.unregister(_ledger.badges)
	SaveCoordinator.release()


## Beginnt den Lauf: Festung mit dem Bonus der Stufe der Form, dann die erste Welle. Einen
## gerasteten Lauf (RunRequest.take_resume) setzt er fort, und der Stand ist verbraucht.
func begin() -> void:
	var resume := RunRequest.take_resume()
	var open := RunSave.open_wave(resume)
	_tier = form.fortress_tier()
	if open.has("fortress_tier"):
		# ADR 0020, Nachtrag „Rasten mitten in der Welle“, Punkt 4.
		_tier = clampi(int(open["fortress_tier"]), 0, _tier)
	GameState.reset()
	var bonuses := SkillBook.bonuses().duplicate()
	bonuses["max_health"] = int(bonuses.get("max_health", 0)) + FortressTier.health_bonus(_tier)
	GameState.apply_skills(bonuses)
	wave = 0
	_over = false
	_last_won = false
	_hud.refresh()
	form.show_fortress(_tier, 0)
	var carry := {}
	for field: String in RUN_CARRY_FIELDS:
		if resume.has(field):
			carry[field] = resume[field]
	if not form.start_run(bonuses, carry):
		return
	if book_results:
		_reported = true
		EventBus.run_started.emit(form.describe())
	_resume_run(resume)
	_start_wave(maxi(1, wave), open)


## Setzt einen gerasteten Lauf fort (ADR 0020) oder merkt sich den Beginn eines neuen.
## Nach `apply_skills` und `run_started`; der Platz ist danach leer.
func _resume_run(state: Dictionary) -> void:
	_run_started_at = int(SessionLog.current().get("started_at", 0))
	_resumed = not state.is_empty()
	if not _resumed:
		return
	GameState.restore_run(state.get("run", {}))
	wave = maxi(1, int(state.get("next_wave", 1)))
	_run_started_at = int(state.get("run_started_at", _run_started_at))
	var level: Dictionary = state.get("level", {})
	RunSave.discard(str(level.get("book", "")), int(level.get("unit", 0)), _profile(),
			str(MapLevel.form_of(level)["kind"]))
	if _reported:
		EventBus.run_resumed.emit(wave, _run_started_at, Array(state.get("added", [])))


## `open`: was eine gerastete Welle schon hinter sich hat (RunSave.open_wave), sonst leer.
func _start_wave(number: int, open := {}) -> void:
	wave = number
	_in_wave = true
	_saved_on_exit = false
	_last_won = false
	_level_at_start = int(open.get("level_at_start", PlayerLevel.level))
	_stats.hide_stats()
	var armor := GameState.fortress_armor
	var carry := _carry_of(open)
	_ledger.badges.new_wave()
	form.start_wave(number, carry)
	if _reported:
		EventBus.wave_started.emit(GameState.current_wave)
	else:
		# Was GameState sonst bei `wave_started` tut.
		GameState.regen_armor()
		GameState.wave_resolved = 0
	if not carry.is_empty():
		GameState.continue_wave(int(carry["total"]) - int(carry["remaining"]), armor)
	_hud.refresh()
	_show_bar(true)
	form.set_input_enabled(true)
	frame.set_active(true)
	_battle_clock.start()


## Die Beiträge der Form in die Plätze des Gerüsts (ADR 0040, Punkt 3).
func _fill_slots() -> void:
	var places := {FightForm.SLOT_HEADER: _header_slot, FightForm.SLOT_INPUT_BAR: _bar_slot}
	for slot: StringName in FightForm.SLOTS:
		var content := form.slot_content(slot)
		if content == null:
			continue
		if slot == FightForm.SLOT_NEXT_WAVE:
			_stats.set_choice(content)
		elif content.get_parent() != null:
			content.reparent(places[slot], false)
		else:
			places[slot].add_child(content)
	_header_slot.visible = _header_slot.get_child_count() > 0
	_bar_slot.visible = _bar_slot.get_child_count() > 0


func _apply_presentation(look: Dictionary) -> void:
	if look.has("reveal_title"):
		_leak_reveal.title = str(look["reveal_title"])
	if look.has("reveal_reportable"):
		_leak_reveal.reportable = bool(look["reveal_reportable"])
	if look.has("reveal_max_hold_time"):
		_leak_reveal.max_hold_time = float(look["reveal_max_hold_time"])


## Die Leiste über der Eingabe steht nur in der Welle, an der Stelle, die die Form dafür hat.
func _show_bar(on: bool) -> void:
	_input_bar.visible = on
	var place := form.bar_place() if form != null else null
	if place != null:
		place.custom_minimum_size = _input_bar.get_combined_minimum_size()


func _process(_delta: float) -> void:
	if not _input_bar.visible:
		return
	var place := form.bar_place()
	if place != null and place.is_visible_in_tree():
		_input_bar.global_position = place.get_global_rect().position
		_input_bar.scale = place.get_global_transform().get_scale()


# --- Wellengrenze -------------------------------------------------------------------

func _on_wave_finished(result: Dictionary) -> void:
	if not _in_wave:
		return
	_close_wave()
	_last_won = true
	if _reported:
		EventBus.wave_cleared.emit(GameState.current_wave, form.describe().merged({
			"fortress_health": GameState.fortress_health,
			"damaged": bool(result.get("damaged", false)),
			"correct": int(result.get("correct", 0)), "missed": int(result.get("missed", 0))}))
	var session := _balance()
	_commit("wave_end")
	Sfx.play(&"wave_cleared")
	await _grow_fortress()
	if not is_inside_tree():
		return
	await _conclude(result, true, session)


## Ist die Stufe der Form nach der gewonnenen Welle gestiegen, wächst die Festung um den
## HP-Bonus des Unterschieds; den Ausbau zeigt die Form.
func _grow_fortress() -> void:
	var now := form.fortress_tier()
	if now <= _tier:
		return
	var bonus := FortressTier.health_bonus(now - _tier)
	_tier = now
	GameState.grow_fortress(bonus)
	_hud.refresh()
	await form.show_fortress(now, bonus)


func _on_fortress_fell(result: Dictionary) -> void:
	if not _in_wave:
		return
	_close_wave()
	_last_won = false
	_over = true
	var session := _balance()
	_report_end()
	_commit("run_end")
	Sfx.play(&"fortress_destroyed")
	await _conclude(result, false, session)


func _close_wave() -> void:
	_in_wave = false
	_battle_clock.stop()
	frame.set_active(false)
	form.set_input_enabled(false)
	_show_bar(false)


func _balance() -> Dictionary:
	return RunBalance.build(SessionLog.current(), PlayerProgress.records_for_display(), wave)


## Auflösung, dann Abschluss (ADR 0040, Punkt 9).
func _conclude(result: Dictionary, won: bool, session: Dictionary) -> void:
	_last_result = result
	var played: Array = result.get("played", [])
	if not played.is_empty():
		await _leak_reveal.play(played)
	if won and is_inside_tree():
		await _reward_unit()
	if not is_inside_tree():
		return
	var correct := int(result.get("correct", 0))
	var missed := int(result.get("missed", 0))
	var score := int(result.get("score", 0))
	var data := {
		"won": won,
		"wave_number": wave,
		"correct": correct,
		"leaked": missed,
		"total": correct + missed,
		"accuracy": 100.0 * float(correct) / float(maxi(1, correct + missed)),
		"score_gained": score,
		"fortress_health": GameState.fortress_health,
		"fortress_tier": _tier,
		"chest": ChestReward.for_wave(score, correct, missed),
		"review": not played.is_empty(),
		"xp_gained": int(result.get("xp", 0)),
		"levels_gained": PlayerLevel.level - _level_at_start,
		"rests": _may_rest(),
		"session": session,
	}
	var look := form.presentation()
	if look.has("missed_name"):
		data["missed_name"] = str(look["missed_name"])
	data.merge(look.get("stats", {}))
	_stats.show_stats(data)


## Hat die Welle die Unit des Levels ganz gemeistert, kommt ihre Cutscene (ADR 0044). Nach
## einer Niederlage zeigt sie die Gebietskarte.
func _reward_unit() -> void:
	if not book_results or not RunRequest.is_level():
		return
	var level := RunRequest.level()
	var book := str(level.get("book", ""))
	var unit := int(level.get("unit", 0))
	if not UnitCutscene.is_due(book, unit):
		return
	await CutscenePlayer.play_unit(self, book, unit)
	_commit("cutscene")


func _on_review() -> void:
	var played: Array = _last_result.get("played", [])
	if played.is_empty():
		return
	_stats.hide_stats()
	await _leak_reveal.play(played, true)
	_stats.resume()


## Der Zauberladen zwischen zwei Wellen (ADR 0014); Käufe gehören dem Profil, auch wo Zauber
## nicht wirken, und werden an der Wellengrenze gleich gespeichert.
func _on_shop() -> void:
	_stats.hide_stats()
	var shop := (load(ProfileBadge.SHOP_SCENE) as PackedScene).instantiate() as SpellShop
	shop.closed.connect(func() -> void:
		shop.queue_free()
		_commit("shop")
		_stats.resume())
	$UI.add_child(shop)


## Die Schatzkiste ist offen: Gold ins Wallet, sofort gespeichert.
func _on_reward(gold: int) -> void:
	if book_results:
		Wallet.earn(gold, true)
	_commit("chest")


func _on_consolation(gold: int) -> void:
	if book_results:
		Wallet.earn(gold)
	_commit("chest")


func _on_next_wave() -> void:
	if _over or not _last_won:
		return
	_start_wave(wave + 1)


## Stufe 2 zurück: ein Lauf, der rasten kann und dessen Festung steht, rastet dabei.
func _on_back_to_menu() -> void:
	if _may_rest() and _last_won and not _over:
		_rest(wave + 1)
	_report_end()
	_commit("run_end")
	frame.leave()


# --- Rasten (ADR 0020, ADR 0040 Punkt 7) ------------------------------------------------

## Kann dieser Lauf rasten? Nur ein Level von der Karte, das nicht nur Boni spielt; ohne
## Buchung (Tests) nur auf einem eigenen `profile`.
func _may_rest() -> bool:
	return RunRequest.keeps_run() and (book_results or not profile.is_empty())


## Rastet Esc mitten in der Welle? Ab der zweiten Welle; ein fortgesetzter Lauf steht immer dort.
func _rests_on_escape() -> bool:
	return _may_rest() and (wave > 1 or _resumed)


## Das Profil des Rastplatzes: das des Lernstands, ohne `UserSettings` (ADR 0006).
func _profile() -> String:
	return profile if not profile.is_empty() else PlayerProgress.player_id


## Legt den Lauf auf seinen Platz: an der Wellengrenze mit der nächsten Welle, mitten in der
## Welle mit der angefangenen und dem, was `open` (FightForm.open_wave) schon hinter sich hat.
func _rest(next_wave: int, open := {}) -> void:
	if not _may_rest():
		return
	RunSave.store(RunSave.build(RunRequest.level(), next_wave,
			int(form.run_carry().get("difficulty", 0)), GameState.run_snapshot(),
			_run_started_at, int(Time.get_unix_time_from_system()), _saved_wave(open)),
			_profile())
	if _reported:
		EventBus.run_suspended.emit(next_wave, int(open.get("remaining", 0)))


## Rasten mitten in der Welle ist eine künstliche Wellengrenze: Commit wie an ihrem Ende.
func _rest_in_wave() -> void:
	var open := form.open_wave()
	form.stop_wave()
	_close_wave()
	_rest(wave, open)
	_report_end()
	_commit("wave_rest")
	frame.leave()


## Die angefangene Welle im Stand, mit den Feldnamen aus ADR 0020 (Nachtrag, Punkt 3);
## leer an der Wellengrenze.
func _saved_wave(open: Dictionary) -> Dictionary:
	if open.is_empty():
		return {}
	var saved := {
		"remaining": int(open.get("remaining", 0)),
		"total": int(open.get("total", 0)),
		"correct": int(open.get("correct", 0)),
		"leaked": int(open.get("missed", 0)),
		"score_gained": int(open.get("score", 0)),
		"xp": int(open.get("xp", 0)),
		"played": Array(open.get("played", [])),
		"level_at_start": _level_at_start,
		"fortress_tier": _tier,
	}
	for field in open:
		if not field in RESULT_FIELDS and not saved.has(field):
			saved[field] = open[field]
	return saved


## Was die Form von einer gerasteten Welle zurückbekommt (FightForm.start_wave), dazu ihre
## eigenen Felder unverändert. Schaden nahm die Festung, wenn etwas falsch war.
static func _carry_of(saved: Dictionary) -> Dictionary:
	if saved.is_empty():
		return {}
	var remaining := maxi(1, int(saved.get("remaining", 1)))
	var missed := maxi(0, int(saved.get("leaked", 0)))
	var carry := {}
	for field in saved:
		if not field in SAVED_FIELDS and not field in RESULT_FIELDS:
			carry[field] = saved[field]
	return carry.merged({
		"remaining": remaining,
		"total": maxi(remaining, int(saved.get("total", remaining))),
		"correct": maxi(0, int(saved.get("correct", 0))),
		"missed": missed,
		"score": maxi(0, int(saved.get("score_gained", 0))),
		"xp": maxi(0, int(saved.get("xp", 0))),
		"damaged": missed > 0,
		"played": Array(saved.get("played", [])).filter(func(card): return card is Dictionary),
	})


## Meldet das Ende des Laufs, einmal; mit der Schwierigkeit zuletzt, wo die Form eine trägt.
func _report_end() -> void:
	if not _reported:
		return
	_reported = false
	var info := {"wave_reached": wave, "last_wave_won": _last_won}
	var carry := form.run_carry()
	if carry.has("difficulty"):
		info["difficulty_last"] = int(carry["difficulty"])
	EventBus.run_ended.emit(form.describe().merged(info))


func _commit(reason: String) -> void:
	if book_results:
		SaveCoordinator.commit(reason)
	_saved_on_exit = true


# --- Pause und Verlassen (FightFrame) ------------------------------------------------

## Das Spiel hat gestockt: pausieren wie mit P, mit Hinweis. Die gestockte Zeit zählt nicht
## als Kampfzeit.
func _on_frame_stalled(ms: int) -> void:
	if frame.is_paused() or frame.is_asking() or not frame.toggle_pause(STALL_NOTE):
		return
	_battle_clock.forget(ms)


func is_paused() -> bool:
	return frame.is_paused()


## Esc: mitten in der Welle eines Laufs, der rasten kann, „Rasten?“; sonst hinaus, nach
## Rückfrage, wenn die Welle schon gebucht hat. Zwischen den Wellen rastet Stufe 2, und
## eine Welle, die schon ausläuft oder in der die Form beschäftigt ist, kommt gleich dort an.
func _ask_leave() -> void:
	if frame.is_leaving() or frame.is_warming() or frame.is_asking():
		return
	if not _in_wave:
		if not (_may_rest() and _last_won and not _over):
			frame.leave()
		return
	if _is_busy():
		return
	var open := form.open_wave()
	_asking_rest = _rests_on_escape()
	if _asking_rest:
		if int(open.get("remaining", 0)) <= 0:
			return
		frame.ask(REST_TITLE, REST_BODY % [wave, int(open["remaining"])], "Rasten",
				"Weiterspielen")
		return
	if int(open.get("correct", 0)) + int(open.get("missed", 0)) == 0:
		frame.leave()
		return
	frame.ask(LEAVE_TITLE, LEAVE_BODY, "Verlassen", "Weiterspielen")


func _on_leave_confirmed() -> void:
	if _asking_rest and _in_wave:
		_rest_in_wave()
	else:
		frame.leave()


func _on_leaving() -> void:
	form.stop_wave()
	form.set_input_enabled(false)
	_show_bar(false)


## Ist der Lauf vorbei? Für Tests.
func over() -> bool:
	return _over
