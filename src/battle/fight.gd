class_name Fight
extends Node
## Das Gerüst eines Laufs (scenes/battle/fight.tscn, ADR 0040): Start hinter dem Schleier,
## Wellengrenze mit Speichern, Auflösung und Abschluss, Pause, Einstellungen, Verlassen und
## die Lauf- und Wellensignale. Die Form (`FightForm`, aus `RunRequest.form_scene`) ist ein
## Kind und führt ihre Wellen; sie meldet sich mit Signalen. Ihre Beiträge hängen in Plätzen.

## Rückfrage beim Verlassen mitten in einer Welle, die schon gebucht hat.
const LEAVE_TITLE := "Kampf verlassen?"
const LEAVE_BODY := "Diese Welle zählt dann nicht. Was du bis zur letzten Kiste geschafft hast, bleibt."
## `BattleClock.kind` je `kind` der Form, wo die Namen abweichen.
const CLOCK_KINDS := {"waves": "wave"}

## Die Form dieses Laufs; vor dem Einhängen setzen, sonst kommt sie aus RunRequest.
var form: FightForm
## Ob der Lauf beim Einhängen beginnt; aus für Tests und Werkbank, die `begin` rufen.
## Vor dem Einhängen setzen.
var auto_start := true
## Ob Lauf- und Wellensignale kommen, gespeichert und Gold gebucht wird; aus für Tests.
## Vor dem Einhängen setzen.
var book_results := true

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
var _warming := false
var _leaving := false
## Die Pause des Spielers läuft.
var _paused := false
var _battle_clock := BattleClock.new()

@onready var _hud: Control = %HUD
@onready var _header_slot: HBoxContainer = %HeaderSlot
@onready var _input_bar: HBoxContainer = %InputBar
@onready var _bar_slot: HBoxContainer = %BarSlot
@onready var _pause_button: Button = %PauseButton
@onready var _stats: PanelContainer = %WaveStats
@onready var _leak_reveal: Control = %LeakReveal
@onready var _pause_overlay: PauseOverlay = %PauseOverlay
@onready var _leave_confirm: ConfirmDialog = %LeaveConfirm
@onready var _scene_zoom: SceneZoom = $SceneZoom


func _ready() -> void:
	if form == null:
		form = (load(RunRequest.form_scene()) as PackedScene).instantiate() as FightForm
	add_child(form)
	move_child(form, 0)
	form.wave_finished.connect(_on_wave_finished)
	form.fortress_fell.connect(_on_fortress_fell)
	form.state_changed.connect(_hud.refresh)
	_fill_slots()
	_apply_presentation(form.presentation())
	SettingsOverlay.attach(self, _may_open_settings, true)
	_pause_button.pressed.connect(_toggle_pause)
	_pause_overlay.toggle_requested.connect(_on_pause_key)
	_pause_overlay.leave_requested.connect(_ask_leave)
	_leave_confirm.confirmed.connect(_on_leave_confirmed)
	_leave_confirm.cancelled.connect(_on_leave_cancelled)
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
	_battle_clock.hold(true)
	begin()
	_scene_zoom.hold()
	_warming = true
	AchievementToast.warm_up(FxWarmup.GLYPHS)
	await form.warm_up()
	AchievementToast.cool_down()
	_warming = false
	if not is_inside_tree():
		return
	_battle_clock.hold(false)
	_scene_zoom.reveal(func(k: float) -> void: form.zoom(lerpf(SceneZoom.FROM, 1.0, k)))


func _exit_tree() -> void:
	get_tree().paused = false
	if not _saved_on_exit:
		SaveCoordinator.discard_uncommitted()
	# Die Uhr hat als Kind schon gemeldet, die Sitzung endet hier: beides bleibt auch von
	# einer abgebrochenen Welle.
	_report_end()
	_commit("run_end" if _saved_on_exit else "run_abort")
	SaveCoordinator.release()


## Beginnt den Lauf: Festung mit dem Bonus der Stufe der Form, dann die erste Welle.
func begin() -> void:
	_tier = form.fortress_tier()
	GameState.reset()
	var bonuses := SkillBook.bonuses().duplicate()
	bonuses["max_health"] = int(bonuses.get("max_health", 0)) + FortressTier.health_bonus(_tier)
	GameState.apply_skills(bonuses)
	wave = 0
	_over = false
	_last_won = false
	_hud.refresh()
	if not form.start_run(bonuses):
		return
	if book_results:
		_reported = true
		EventBus.run_started.emit(form.describe())
	_start_wave(1)


func _start_wave(number: int) -> void:
	wave = number
	_in_wave = true
	_saved_on_exit = false
	_last_won = false
	_level_at_start = PlayerLevel.level
	_stats.hide_stats()
	form.start_wave(number, {})
	if _reported:
		EventBus.wave_started.emit(GameState.current_wave)
	else:
		# Was GameState sonst bei `wave_started` tut.
		GameState.regen_armor()
		GameState.wave_resolved = 0
	_hud.refresh()
	_show_bar(true)
	form.set_input_enabled(true)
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
	_pause_button.disabled = not on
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
	var last := bool(result.get("last", false))
	_close_wave()
	_last_won = true
	if _reported:
		EventBus.wave_cleared.emit(GameState.current_wave, form.describe().merged({
			"fortress_health": GameState.fortress_health,
			"damaged": bool(result.get("damaged", false)),
			"correct": int(result.get("correct", 0)), "missed": int(result.get("missed", 0))}))
	# Die Bilanz vor dem Laufende: `run_ended` leert die Sitzung (RunBalance).
	var session := _balance()
	if last:
		_over = true
		_report_end()
	_commit("run_end" if last else "wave_end")
	Sfx.play(&"wave_cleared")
	await _conclude(result, true, session)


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
	form.set_input_enabled(false)
	_show_bar(false)
	if _paused:
		_toggle_pause()
	_leave_confirm.hide()


func _balance() -> Dictionary:
	return RunBalance.build(SessionLog.current(), PlayerProgress.records_for_display(), wave)


## Auflösung, dann Abschluss (ADR 0040, Punkt 9).
func _conclude(result: Dictionary, won: bool, session: Dictionary) -> void:
	_last_result = result
	var played: Array = result.get("played", [])
	if not played.is_empty():
		await _leak_reveal.play(played)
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
		"mastered": PlayerProgress.mastered_count(),
		"fortress_tier": _tier,
		"chest": ChestReward.for_wave(score, correct, missed),
		"review": not played.is_empty(),
		"xp_gained": int(result.get("xp", 0)),
		"levels_gained": PlayerLevel.level - _level_at_start,
		"run_over": bool(result.get("last", false)),
		"rests": false,
		"session": session,
	}
	var look := form.presentation()
	if look.has("missed_name"):
		data["missed_name"] = str(look["missed_name"])
	_stats.show_stats(data)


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


func _on_back_to_menu() -> void:
	_report_end()
	_commit("run_end")
	_leave()


## Meldet das Ende des Laufs, einmal.
func _report_end() -> void:
	if not _reported:
		return
	_reported = false
	EventBus.run_ended.emit(form.describe().merged(
			{"wave_reached": wave, "last_wave_won": _last_won}))


func _commit(reason: String) -> void:
	if book_results:
		SaveCoordinator.commit(reason)
	_saved_on_exit = true


# --- Pause und Verlassen --------------------------------------------------------------

## Esc außerhalb der Pause; in der Pause meldet `PauseOverlay.leave_requested`.
func _input(event: InputEvent) -> void:
	if _leave_confirm.visible or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	_ask_leave()


## P bzw. Strg+P, für jede Form gleich.
func _on_pause_key(_bare: bool) -> void:
	if _leave_confirm.visible:
		return
	if _toggle_pause():
		_pause_overlay.consume()


## Pausiert oder setzt fort; false, wenn gerade keine Pause möglich ist (außerhalb einer
## Welle, in Überblendungen, wenn der Baum schon steht).
func _toggle_pause() -> bool:
	if _paused:
		_paused = false
		_pause_overlay.hide_pause()
		get_tree().paused = false
		if not _leave_confirm.visible:
			form.set_input_enabled(true)
		return true
	if not _in_wave or _warming or _leaving or _scene_zoom.is_running() or get_tree().paused:
		return false
	_paused = true
	get_tree().paused = true
	form.set_input_enabled(false)
	_pause_overlay.show_pause()
	return true


func is_paused() -> bool:
	return _paused


## Hinaus, nach Rückfrage, wenn die laufende Welle schon gebucht hat.
func _ask_leave() -> void:
	if _leaving or _warming or _leave_confirm.visible:
		return
	var open := form.open_wave() if _in_wave else {}
	if not _in_wave or int(open.get("correct", 0)) + int(open.get("missed", 0)) == 0:
		_leave()
		return
	_battle_clock.hold(true)
	form.set_input_enabled(false)
	_leave_confirm.ask(LEAVE_TITLE, LEAVE_BODY, "Verlassen", "Weiterspielen")


func _on_leave_confirmed() -> void:
	_leave()


func _on_leave_cancelled() -> void:
	_battle_clock.hold(false)
	if _in_wave and not _paused:
		form.set_input_enabled(true)


func _leave() -> void:
	if _scene_zoom.is_running() or _warming or _leaving:
		return
	# Der Zoom hinaus braucht den laufenden Baum.
	if _paused:
		_toggle_pause()
	_leaving = true
	_battle_clock.stop()
	form.set_input_enabled(false)
	_show_bar(false)
	MapSelection.zoom_out = RunRequest.is_level()
	_scene_zoom.cover(func(k: float) -> void: form.zoom(lerpf(1.0, SceneZoom.FROM, k)))
	await _scene_zoom.finished
	get_tree().change_scene_to_file(RunRequest.return_scene())


## Nicht in Überblendungen.
func _may_open_settings() -> bool:
	return not (_warming or _leaving or _scene_zoom.is_running())


## Ist der Lauf vorbei? Für Tests.
func over() -> bool:
	return _over
