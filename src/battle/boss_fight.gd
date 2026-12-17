extends Control
## Der Bosskampf (scenes/battle/boss_fight.tscn, ADR 0005): Sätze aus der `sentence_rule`
## des Bosses über dem Bereich des Laufs, je Treffer 1 HP. Bewertet über SentenceJudge;
## die Musterlösung kommt nach jedem Urteil, nie nach einem leeren Versuch. Der Dienst
## (LocalModelServer, ein Kind dieser Szene) läuft vom Betreten bis zum Verlassen. Blasen
## ploppen über `scale` und `modulate`, nie über die Größe, damit das Layout stillsteht.
## Pause, Einstellungen und Verlassen kommen aus `FightFrame` (ADR 0040, Punkt 10).

const SELF_SCENE := "res://scenes/battle/boss_fight.tscn"
const BOSS_ID := "boss.grammar_golem"

## Ab welcher Güte (0..1) eine Antwort trifft: 0,7 (weggelassene Kleinigkeit) ja, eine
## Stolperstelle (0,35) nicht.
const HIT_QUALITY := 0.6
## Wie viele Sätze, wenn der Boss es nicht selbst sagt.
const DEFAULT_COUNT := 5
## Wie viel HP, wenn der Boss es nicht selbst sagt.
const DEFAULT_HP := 3

## Was der Boss in seiner Blase sagt (Ich-Form).
const WAKING_TEXT := "Wer stört meinen Schlaf …? Warte, gleich bin ich wach."
const IDLE_TEXT := "Übersetze das, wenn du kannst!"
const THINKING_TEXT := "Hmm … lass mich sehen …"
const EXPLAINING_TEXT := "Moment, ich schreibe dir auf, was nicht stimmt …"
const HIT_LINES := ["Autsch! Das saß.", "Uff! Meine Knochen klappern!", "Nein! Das war richtig!"]
const MISS_LINES := ["Ha! Daneben!", "Knapp vorbei, hehe!", "Das bringt mich nicht zu Fall!"]
const NO_VERDICT_TEXT := "Das kann ich nicht beurteilen — das zählt nicht als Treffer."
const WON_TEXT := "Neiiin … ich zerfalle zu Staub! Du hast gewonnen!"
const LOST_TEXT := "Meine Sätze sind aus. Beim nächsten Mal kriege ich dich!"
## Die große Zeile in der Blase, wenn der Kampf vorbei ist.
const WON_FAREWELL := "🏆 Du hast den Satzmeister besiegt!"
const LOST_FAREWELL := "💨 Er ist fort — für diesmal."
## Der Ausruf in der Bildmitte.
const HIT_SHOUT := "TREFFER!"
const MISS_SHOUT := "DANEBEN!"
const WON_SHOUT := "SIEG!"
const HIT_SHOUT_TINT := Color(1.0, 0.86, 0.3)
const MISS_SHOUT_TINT := Color(0.65, 0.85, 1.0)
const EMPTY_POOL_TEXT := "Für den Satzmeister passt kein Satz zu deiner Auswahl. Wähle eine Unit mit Sätzen oder im Expertenmodus mehr Units aus."
const NO_MODEL_NOTE := "Ohne Sprachmodell zählt nur, was als Lösung hinterlegt ist. Das Modell gibt es unter „Inhalte“."
const MODEL_NOTE := "Das Sprachmodell läuft auf diesem Rechner; nichts verlässt ihn."
const FAILED_MODEL_NOTE := "Das Sprachmodell ließ sich nicht starten — es zählt nur, was als Lösung hinterlegt ist."
const CLOUD_NOTE := "Übersetzungen, die nicht als Lösung hinterlegt sind, bewertet ein Modell bei Anthropic."
## Rückfrage beim Verlassen, wenn schon ein Satz geurteilt ist.
const LEAVE_TITLE := "Kampf verlassen?"
const LEAVE_BODY := "Der Kampf zählt dann nicht. Beim nächsten Mal beginnt er von vorn."

## Ob beim Betreten der lokale Dienst gestartet wird; aus für Tests. Vor dem Einhängen setzen.
var start_service := true
## Für Tests: ein erfundenes Stufe-1-Backend statt LocalModelBackend. Vor dem Einhängen setzen.
var fake_backend: Callable = Callable()
var fake_explainer: Callable = Callable()
## Ob ein Sieg von der Karte in BossRecord gebucht wird; aus für Tests. Vor dem Einhängen
## setzen.
var record_wins := true

var boss: Dictionary = {}
var sentences: Array = []
var hp := 0
var max_hp := 0
var index := 0
var hits := 0

@onready var _stage: BossStage = %Stage
@onready var _frame: FightFrame = %Frame
@onready var _boss_bubble: SpeechBubble = %BossBubble
@onready var _result_bubble: SpeechBubble = %ResultBubble
@onready var _player_bubble: SpeechBubble = %PlayerBubble
@onready var _hp_bar: ProgressBar = %HpBar
@onready var _flash: ColorRect = %Flash
@onready var _shout: Label = %Shout
@onready var _back_button: Button = %BackButton
@onready var _boss_name: Label = %BossName
@onready var _hp_label: Label = %HpLabel
@onready var _golem_line: Label = %GolemLine
@onready var _round_label: Label = %RoundLabel
@onready var _source_text: Label = %SourceText
@onready var _answer_edit: LineEdit = %AnswerEdit
@onready var _submit_button: Button = %SubmitButton
@onready var _verdict_label: Label = %VerdictLabel
@onready var _explanation_label: Label = %ExplanationLabel
@onready var _reference_label: Label = %ReferenceLabel
@onready var _model_note: Label = %ModelNote
@onready var _next_button: Button = %NextButton

var _judge: SentenceJudge
var _backend: LocalModelBackend
var _server: LocalModelServer
var _cloud: CloudModelBackend
## Der Dienst lädt noch — solange nimmt der Satzmeister keine Antwort an.
var _waking := false
## Diese Runde ist entschieden; „Weiter" führt zum nächsten Satz.
var _decided := false
var _over := false
var _answer := ""
var _hp_tween: Tween
var _shout_tween: Tween
var _result_shown := false
## Kampfzeit (SessionLog), von `boss_started` bis zum Ende oder Verlassen.
var _battle_clock := BattleClock.new()


func _ready() -> void:
	_judge = SentenceJudge.new()
	add_child(_judge)
	_judge.refined.connect(_on_refined)
	_judge.denied.connect(_on_denied)
	_judge.explained.connect(_on_explained)
	_judge.gave_up.connect(_on_gave_up)

	_back_button.pressed.connect(_ask_leave)
	_submit_button.pressed.connect(_submit)
	_answer_edit.text_submitted.connect(func(_t: String): _submit())
	_next_button.pressed.connect(_next)

	add_child(_battle_clock)
	_frame.bind(self, _battle_clock, is_busy, is_typing, Callable(), _scale_to)
	_frame.leave_requested.connect(_ask_leave)
	_frame.confirmed.connect(_frame.leave)
	_frame.leaving.connect(_judge.cancel)
	var chosen := ContentRegistry.get_entry("bosses", BOSS_ID)
	begin(chosen, pick_sentences(chosen))
	_attach_stage_one()
	_frame.open(_warm_up)


## Bühne und Ausruf einmal zeigen, solange der Schleier zu ist. Der Ausruf bekommt danach
## seine Größe zurück, sonst bliebe er so breit wie der lange Text.
func _warm_up() -> void:
	var shout_size := _shout.size
	_shout.text = HIT_SHOUT + MISS_SHOUT + WON_SHOUT
	_shout.modulate.a = 1.0
	await _stage.warm_up()
	_shout.modulate.a = 0.0
	_shout.text = ""
	_shout.size = shout_size


func _scale_to(factor: float) -> void:
	pivot_offset = size * 0.5
	scale = Vector2(factor, factor)


## Die Spitzen der Boss-Blasen folgen seinem Kopf.
func _process(_delta: float) -> void:
	var mouth := _stage.mouth_on_screen()
	if mouth != Vector2.INF:
		_boss_bubble.point_at(mouth)
		_result_bubble.point_at(mouth)


## Wartet der Satzmeister auf ein Urteil? Dann keine Pause und keine Einstellungen.
func is_busy() -> bool:
	return _judge.pending()


## Wird gerade die Antwort getippt? Dann ist ein bares P ein Buchstabe.
func is_typing() -> bool:
	return _answer_edit.editable and _answer_edit.has_focus()


## Die Sätze des Kampfes: aus der Regel des Bosses über dem Bereich des Laufs, ohne
## Wiederholung, gewichtet nach dem Netto-Maß wie im Wave-Pool.
static func pick_sentences(the_boss: Dictionary) -> Array:
	var rule: Dictionary = the_boss.get("sentence_rule", {})
	var count := int(rule.get("count", DEFAULT_COUNT))
	var pool := SentenceSelector.pool_for_boss(the_boss, RunRequest.sentence_pool())
	var selector := SentenceSelector.new()
	var used := {}
	var out: Array = []
	for i in count:
		var sentence := selector.pick(pool, used)
		if sentence.is_empty():
			break
		used[str(sentence.get("id", ""))] = true
		out.append(sentence)
	return out


## Stellt den Kampf auf; Tests geben hier eigenen Boss und eigene Sätze hinein.
func begin(the_boss: Dictionary, the_sentences: Array) -> void:
	boss = the_boss
	sentences = the_sentences
	max_hp = maxi(1, int(boss.get("hp", DEFAULT_HP)))
	hp = max_hp
	index = 0
	hits = 0
	_over = false
	_boss_name.text = str(boss.get("name", "Boss"))
	_hp_bar.max_value = max_hp
	_render_hp()
	_stage.wake()
	_show_result(false)
	if sentences.is_empty():
		_over = true
		_frame.set_active(false)
		_golem_line.text = EMPTY_POOL_TEXT
		_round_label.text = ""
		_source_text.text = "—"
		_lock_answer("⚔ Angreifen")
		_next_button.disabled = true
		return
	EventBus.boss_started.emit(str(boss.get("id", "")))
	_battle_clock.kind = str(boss.get("id", BOSS_ID))
	_battle_clock.start()
	_frame.set_active(true)
	_present()


## Hängt Stufe 1 ein und startet — wenn installiert — den Dienst.
func _attach_stage_one() -> void:
	if fake_backend.is_valid():
		_judge.model_backend = fake_backend
		_judge.explainer = fake_explainer
		_model_note.text = MODEL_NOTE
		return
	if uses_cloud():
		_attach_cloud()
		return
	_backend = LocalModelBackend.new()
	add_child(_backend)
	if not start_service or not ModelService.installed():
		_model_note.text = NO_MODEL_NOTE
		return
	_server = LocalModelServer.new()
	add_child(_server)
	_backend.url = _server.url()
	_waking = true
	_model_note.text = ""
	_render_answer_gate()
	var started := await _server.start()
	_waking = false
	if not is_inside_tree():
		return
	if started:
		_judge.model_backend = _backend.judge
		_judge.explainer = _backend.explain
		_model_note.text = MODEL_NOTE
	else:
		_model_note.text = FAILED_MODEL_NOTE
	_render_answer_gate()


## Urteilt die Cloud statt des lokalen Modells (ADR 0025)? Nur mit Schlüssel und Zustimmung.
static func uses_cloud() -> bool:
	return UserSettings.sentence_cloud() and ApiKeys.available()


func _attach_cloud() -> void:
	_cloud = CloudModelBackend.new()
	_cloud.model = CloudModelBackend.SENTENCE_MODEL
	_cloud.http_timeout = LocalModelBackend.HTTP_TIMEOUT
	add_child(_cloud)
	_cloud.sentence_answered.connect(_log_cloud)
	_judge.model_backend = _cloud.judge
	_judge.explainer = _cloud.explain
	_model_note.text = CLOUD_NOTE


## Bucht den Verbrauch eines Cloud-Urteils (WritingLog, `kind` "sentence"). Was nichts
## gekostet hat — kein Netz, kein Schlüssel —, wird nicht gebucht.
func _log_cloud(sentence_id: String, reply: Dictionary) -> void:
	var usage: Dictionary = reply.get("usage", {})
	if int(usage.get("input_tokens", 0)) + int(usage.get("output_tokens", 0)) == 0:
		return
	WritingLog.record({
		"kind": "sentence",
		"boss": str(boss.get("id", "")),
		"task": sentence_id,
		"model": str(usage.get("model", "")),
		"in": int(usage.get("input_tokens", 0)),
		"out": int(usage.get("output_tokens", 0)),
		"cr": int(usage.get("cache_read_input_tokens", 0)),
		"cw": int(usage.get("cache_creation_input_tokens", 0)),
		"s": snappedf(float(usage.get("seconds", 0.0)), 0.1),
		"failed": (reply.get("result", {}) as Dictionary).is_empty(),
	}, PlayerProgress.player_id)


## Zeigt den aktuellen Satz.
func _present() -> void:
	var sentence: Dictionary = sentences[index]
	_decided = false
	_answer = ""
	_round_label.text = "Satz %d von %d" % [index + 1, sentences.size()]
	_source_text.text = str(sentence.get("source_text", "—"))
	_verdict_label.text = ""
	_explanation_label.text = ""
	_reference_label.text = ""
	_answer_edit.text = ""
	_next_button.disabled = true
	_next_button.text = "Weiter"
	_render_answer_gate()
	_stage.resume()
	_boss_bubble.pop()
	_show_result(false)


## Sperrt oder öffnet die Eingabe; der Knopf sagt, worauf gewartet wird.
func _render_answer_gate() -> void:
	if _over or _decided:
		return
	if _waking:
		_golem_line.text = WAKING_TEXT
		_lock_answer("💤 Er erwacht …")
	elif _judge.pending():
		_golem_line.text = THINKING_TEXT
		_lock_answer("🤔 Er prüft …")
		_stage.listen()
		_boss_bubble.wobble(true)
	else:
		_golem_line.text = IDLE_TEXT
		_answer_edit.editable = true
		_submit_button.disabled = false
		_submit_button.text = "⚔ Angreifen"
		if is_visible_in_tree():
			SettingsOverlay.give_focus(_answer_edit)


func _lock_answer(label: String) -> void:
	_answer_edit.editable = false
	_submit_button.disabled = true
	_submit_button.text = label


func _submit() -> void:
	if _over or _decided or _waking or _judge.pending():
		return
	var typed := _answer_edit.text.strip_edges()
	if typed.is_empty():
		# Nichts getippt ist kein Versuch: der Satz bleibt stehen.
		_verdict_label.text = SentenceCard.EMPTY_FEEDBACK
		_show_result(true)
		return
	_answer = typed
	var card := _judge.judge(sentences[index], typed)
	if bool(card.get("sure", true)):
		_decide(card)
	elif _judge.pending():
		_verdict_label.text = ""
		_render_answer_gate()
	else:
		# Kein Modell: die Karte hat kein Urteil, und ohne Urteil gibt es keinen Treffer.
		_decide(card, NO_VERDICT_TEXT)


## Die Runde ist entschieden. `headline` überschreibt die Zeile über dem Ergebnis.
##
## `explanation_coming`: die Erklärung rechnet noch; Rückmeldung und Musterlösung bleiben
## leer bis `_on_explained`, die Rückmeldung der Karte ist nicht das Urteil des Modells.
func _decide(result: Dictionary, headline := "", explanation_coming := false) -> void:
	_decided = true
	var hit := float(result.get("quality", 0.0)) >= HIT_QUALITY
	if hit:
		hits += 1
		hp = maxi(0, hp - 1)
		_render_hp()
	_golem_line.text = _line(HIT_LINES) if hit else (headline if not headline.is_empty() else _line(MISS_LINES))
	_verdict_label.text = "" if explanation_coming else str(result.get("feedback", ""))
	_reference_label.text = "" if explanation_coming else _reference_text()
	_lock_answer("⚔ Angreifen")
	_next_button.disabled = false
	SettingsOverlay.give_focus.call_deferred(_next_button)
	_react(hit, headline.is_empty())
	_show_result(true)
	var sentence: Dictionary = sentences[index]
	EventBus.boss_answer_judged.emit(str(sentence.get("id", "")), _answer, {
		"quality": float(result.get("quality", 0.0)),
		"stage": str(result.get("stage", "")),
		"sure": bool(result.get("sure", false)),
		"hit": hit,
	})
	if hp == 0 or index + 1 >= sentences.size():
		_next_button.text = "Ergebnis"


func _on_refined(result: Dictionary) -> void:
	_decide(result)


## Das Modell sagt „falsch“. Das steht sofort da, „Weiter“ ist frei, die Erklärung kommt nach.
func _on_denied(result: Dictionary) -> void:
	_decide(result, "", _judge.explaining())
	if _judge.explaining():
		_golem_line.text = EXPLAINING_TEXT
		_explanation_label.text = "…"
		_result_bubble.wobble(true)


func _on_explained(result: Dictionary) -> void:
	var text := str(result.get("explanation", ""))
	if _golem_line.text == EXPLAINING_TEXT:
		_golem_line.text = _line(MISS_LINES)
	_result_bubble.wobble(false)
	_explanation_label.text = text
	_reference_label.text = _reference_text()
	# Ohne gefundenen Fehler nur die Musterlösung (ADR 0005); sonst ersetzt die Erklärung die
	# Rückmeldung der Karte.
	_verdict_label.text = "" if text.is_empty() else "Das stimmt noch nicht:"
	if not text.is_empty():
		var sentence: Dictionary = sentences[index]
		EventBus.boss_answer_explained.emit(str(sentence.get("id", "")), text)
	_result_bubble.pop()


## Aus dem Satz, nicht aus dem Ergebnis: so ist sie da, egal welche Stufe geurteilt hat.
func _reference_text() -> String:
	return "Musterlösung: %s" % str(sentences[index].get("reference_translation", ""))


func _on_gave_up() -> void:
	if _decided:
		return
	_decide(SentenceCard.evaluate(sentences[index], _answer), NO_VERDICT_TEXT)


func _next() -> void:
	if _over:
		get_tree().change_scene_to_file(SELF_SCENE)
		return
	if not _decided:
		return
	_judge.cancel()
	if hp == 0 or index + 1 >= sentences.size():
		_finish()
		return
	index += 1
	_present()


func _finish() -> void:
	_over = true
	_frame.set_active(false)
	var won := hp == 0
	_golem_line.text = WON_TEXT if won else LOST_TEXT
	_round_label.text = "%d von %d Sätzen getroffen" % [hits, index + 1]
	_source_text.text = WON_FAREWELL if won else LOST_FAREWELL
	_verdict_label.text = ""
	_explanation_label.text = ""
	_reference_label.text = ""
	_lock_answer("⚔ Angreifen")
	_next_button.disabled = false
	_next_button.text = "Noch einmal"
	SettingsOverlay.give_focus.call_deferred(_next_button)
	_show_result(false)
	_boss_bubble.pop()
	if won:
		_stage.fall()
		_cheer(WON_SHOUT, HIT_SHOUT_TINT)
		Sfx.play(&"wave_cleared")
	else:
		_stage.leave()
	_battle_clock.stop()
	EventBus.boss_ended.emit(str(boss.get("id", "")), won)
	if won:
		_record_win()


## Ein Sieg zählt auf der Karte (ADR 0006); einer aus dem Expertenmodus gehört zu keiner Unit.
func _record_win() -> void:
	var unit := RunRequest.unit_key()
	if unit.is_empty() or not record_wins:
		return
	BossRecord.record_win(unit, PlayerProgress.player_id)
	# Der Sieg steht schon in seiner Datei; der Commit legt die Sicherung dazu (ADR 0024).
	SaveCoordinator.commit("boss_end")
	EventBus.boss_won.emit(str(boss.get("id", "")), unit)


func _render_hp() -> void:
	_hp_label.text = "❤ %d/%d" % [hp, max_hp]
	if _hp_tween != null:
		_hp_tween.kill()
	_hp_tween = create_tween()
	_hp_tween.tween_property(_hp_bar, "value", float(hp), 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Die Bühne spielt das Urteil vor; ohne Urteil (`judged` = false) geht der Boss weiter.
func _react(hit: bool, judged: bool) -> void:
	_boss_bubble.wobble(false)
	_boss_bubble.pop()
	if hit:
		_stage.hurt(hp == 0)
		_cheer(HIT_SHOUT, HIT_SHOUT_TINT)
		_flash.modulate.a = 1.0
		create_tween().tween_property(_flash, "modulate:a", 0.0, 0.4)
		Sfx.play(&"monster_kill")
	elif judged:
		_stage.gloat()
		_cheer(MISS_SHOUT, MISS_SHOUT_TINT)
		Sfx.play(&"wrong_answer")
	else:
		_stage.resume()


## Der Ausruf in der Bildmitte: ploppt auf, steht kurz, verfliegt nach oben.
func _cheer(text: String, tint: Color) -> void:
	if _shout_tween != null:
		_shout_tween.kill()
	_shout.text = text
	_shout.pivot_offset = _shout.size / 2.0
	_shout.scale = Vector2.ONE * 0.4
	_shout.modulate = Color(tint.r, tint.g, tint.b, 1.0)
	_shout.rotation = randf_range(-0.12, 0.12)
	_shout_tween = create_tween()
	_shout_tween.tween_property(_shout, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shout_tween.tween_interval(0.5)
	_shout_tween.tween_property(_shout, "modulate:a", 0.0, 0.4)


## Die Blase mit Rückmeldung und Erklärung; leer ist sie durchsichtig, nicht weg.
func _show_result(on: bool) -> void:
	if not on:
		_result_bubble.wobble(false)
	if on == _result_shown:
		return
	_result_shown = on
	create_tween().tween_property(_result_bubble, "modulate:a", 1.0 if on else 0.0, 0.2)
	if on:
		_result_bubble.pop()


func _line(lines: Array) -> String:
	return str(lines[randi() % lines.size()])


## Esc und „Zurück“: nach Rückfrage, sobald ein Satz geurteilt ist und der Kampf noch läuft.
## Auch während eines Urteils: das Warten auf den Dienst hält niemanden fest.
func _ask_leave() -> void:
	if _over or (index == 0 and not _decided):
		_frame.leave()
		return
	_frame.ask(LEAVE_TITLE, LEAVE_BODY, "Verlassen", "Weiterkämpfen")


## Ist der Kampf vorbei? Für Tests und für die Anzeige.
func over() -> bool:
	return _over


## Hat der Spieler gewonnen? Nur sinnvoll, wenn `over()`.
func won() -> bool:
	return _over and hp == 0
