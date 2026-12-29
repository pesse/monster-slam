class_name MasteryCelebration
extends Control
## Feier im Kampf, wenn eine Aufgabe, ein Wort oder ein Fachbegriff gemeistert ist (Issue #23),
## dazu Plaketten (Issue #63). `started` meldet die Dauer, die Pause macht der Aufrufer. Im
## selben Frame feiert jedes Wort und jeder Begriff, eine Aufgabe nur ohne sie; Plaketten danach.
## Eine Plakette endet vorzeitig mit der Leertaste, mit Enter (öffnet die Eingabe) oder mit
## einer abgeschickten Antwort; dann kommt `cut_short`.

signal started(duration_ms: int)
## Die laufende Plakette endet `remaining_ms` vor ihrer Zeit.
signal cut_short(remaining_ms: int)
signal finished()

## REGAINED ist die Aufgaben-Feier nach einem Rückfall, TERM die Wort-Feier für einen
## Fachbegriff. Unter Aufgaben geht die größere vor.
enum Kind { NONE, REGAINED, TASK, WORD, TERM, BADGE }

## Dauer je Feier (ms).
const TASK_MS := 1200
const WORD_MS := 2000
const BADGE_MS := 2500
## Ausblenden einer weggedrückten Plakette (s).
const SKIP_FADE_S := 0.12
## Wort-Feier (ms): Versatz der zweiten Funkenwelle, Dauer von Glut und Blitzen.
const WORD_GLITTER_DELAY_MS := 350
const WORD_EMBERS_MS := 1300
const WORD_LIGHTNING_MS := 900
## Bildflash der Wort-Feier: Deckkraft und Abklingen (s).
const FLASH_ALPHA := 0.6
const FLASH_FADE_S := 0.35
## Aufspringen des Inhalts: Anfangsgröße (Faktor), Sprung, Ein- und Ausblenden (s).
const POP_FROM := 0.4
const POP_S := 0.3
const FADE_IN_S := 0.15
const FADE_OUT_S := 0.3

## Im selben Frame gemeldete Aufgabe, die größte Feier zählt.
var _pending: Kind = Kind.NONE
var _pending_id: String = ""
## Im selben Frame gemeldete Wörter und Begriffe als [Kind, id].
var _pending_words: Array = []
var _flush_queued: bool = false
## Im selben Frame gemeldete Plaketten; sie stellen sich hinter die Meister-Feier.
var _pending_badges: Array = []
var _playing: bool = false
## Wartende Feiern als [Kind, id], älteste zuerst.
var _queue_list: Array = []
## Angehalten (hold): Feiern stellen sich an, starten aber erst mit release().
var _held: bool = false
## Steht gerade eine Plakette, die sich wegdrücken lässt?
var _badge_up := false
## Ist die Antwort-Eingabe offen? Dann gehört die Leertaste dem Wort.
var _typing := false
## Das Aufspringen von `_pop_in`; eine weggedrückte Plakette bricht es ab.
var _pop_tween: Tween

@onready var _flash: ColorRect = $Flash
@onready var _origin: Control = $Origin
@onready var _embers: GPUParticles2D = $Bottom/WordEmbers
@onready var _glitter: GPUParticles2D = $Origin/WordGlitter
@onready var _lightning: Lightning = $Origin/Lightning
@onready var _content: Control = $Content
@onready var _headline: Label = %Headline
@onready var _detail: Label = %Detail
@onready var _badge_content: Control = $BadgeContent
@onready var _badge_fx: Node2D = $Origin/BadgeFx
@onready var _plate: BadgePlate = %Plate
@onready var _badge_title: Label = %BadgeTitle
@onready var _badge_detail: Label = %BadgeDetail


func _ready() -> void:
	visible = false
	EventBus.task_mastered.connect(_on_task_mastered)
	EventBus.task_regained.connect(func(task_id: String) -> void: celebrate(Kind.REGAINED, task_id))
	EventBus.lexeme_mastered.connect(_on_lexeme_mastered)
	EventBus.term_mastered.connect(func(term_id: String) -> void: celebrate(Kind.TERM, term_id))
	EventBus.typing_started.connect(func() -> void:
		_typing = true
		skip_badge())
	EventBus.typing_stopped.connect(func() -> void: _typing = false)
	EventBus.answer_submitted.connect(func(_text: String) -> void: skip_badge())


## Die Leertaste drückt eine Plakette weg, solange nicht getippt wird. Enter öffnet die
## Eingabe und kommt über `typing_started`.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not _badge_up or _typing or key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		skip_badge()


## Beendet die laufende Plakette vorzeitig; ohne Plakette nichts.
func skip_badge() -> void:
	_badge_up = false


func _on_task_mastered(task_id: String) -> void:
	celebrate(Kind.TASK, task_id)


func _on_lexeme_mastered(lexeme_id: String) -> void:
	celebrate(Kind.WORD, lexeme_id)


## Meldet eine Feier an, ohne dass eine Meisterung in die Spur geht.
func celebrate(kind: Kind, id: String) -> void:
	if _is_big(kind):
		_pending_words.append([kind, id])
	elif kind > _pending:
		_pending = kind
		_pending_id = id
	if not _flush_queued:
		_flush_queued = true
		_flush.call_deferred()


## Meldet eine Plakette an (Badges.make). Wie eine Meisterung erst zum Frame-Ende, damit
## die Meister-Feier derselben Antwort vorgeht.
func announce(badge: Dictionary) -> void:
	_pending_badges.append(badge)
	if not _flush_queued:
		_flush_queued = true
		_flush.call_deferred()


func _flush() -> void:
	_flush_queued = false
	var kind := _pending
	var id := _pending_id
	_pending = Kind.NONE
	_pending_id = ""
	if not _pending_words.is_empty():
		_queue_list.append_array(_pending_words)
	elif kind != Kind.NONE:
		_queue_list.append([kind, id])
	_pending_words.clear()
	for badge in _pending_badges:
		_queue_list.append([Kind.BADGE, badge])
	_pending_badges.clear()
	if _queue_list.is_empty():
		return
	if not _playing and not _held:
		_run()


## Hält neue Feiern zurück, bis release() kommt.
func hold() -> void:
	_held = true


## Lässt zurückgehaltene Feiern laufen. Startet eine, kommt `started` noch in diesem Aufruf.
func release() -> void:
	_held = false
	if not _playing and not _flush_queued and not _queue_list.is_empty():
		_run()


## Vorwärmen (FxWarmup): zeigt Blitze und die Schriften mit `glyphs`; die Partikel zündet
## ShaderSteps.emit. Ohne Klang, ohne `started`, an der Warteschlange vorbei. Danach cool_down().
func warm_up(glyphs: String) -> void:
	if is_busy():
		return
	_headline.theme_type_variation = &"CelebrateWord"
	_headline.text = glyphs
	_detail.text = glyphs
	_content.modulate = Color.WHITE
	_content.visible = true
	_badge_title.text = glyphs
	_badge_detail.text = glyphs
	_plate.setup(&"gold", "0123456789")
	_badge_content.modulate = Color.WHITE
	_badge_content.visible = true
	_flash.modulate.a = FLASH_ALPHA
	visible = true
	_lightning.play(size.length() / 2.0, 50)


func cool_down() -> void:
	if is_busy():
		return
	for system in particles():
		system.emitting = false
	_flash.modulate.a = 0.0
	visible = false


## Alle Partikelsysteme, zum Vorwärmen.
func particles() -> Array[GPUParticles2D]:
	var found: Array[GPUParticles2D] = []
	for node in find_children("*", "GPUParticles2D", true, false):
		found.append(node as GPUParticles2D)
	return found


func is_busy() -> bool:
	return _playing or _flush_queued or not _queue_list.is_empty()


func is_playing() -> bool:
	return _playing


func _run() -> void:
	_playing = true
	while not _queue_list.is_empty():
		var next: Array = _queue_list.pop_front()
		if next[0] == Kind.BADGE:
			await _play_badge(next[1])
		else:
			await _play(next[0], next[1])
	visible = false
	_playing = false
	finished.emit()


static func _is_big(kind: Kind) -> bool:
	return kind == Kind.WORD or kind == Kind.TERM


func _play(kind: Kind, id: String) -> void:
	var big := _is_big(kind)
	var duration := WORD_MS if big else TASK_MS
	# Inhalt vor dem Einblenden festlegen (CONVENTIONS „Oberfläche“).
	_headline.theme_type_variation = &"CelebrateWord" if big else &"CelebrateTask"
	match kind:
		Kind.WORD:
			_headline.text = "Wort gemeistert!"
			_detail.text = _word_label(id)
		Kind.TERM:
			_headline.text = "Begriff gemeistert!"
			_detail.text = str(ContentRegistry.term(id).get("term", ""))
		_:
			_headline.text = "Aufgabe sitzt wieder!" if kind == Kind.REGAINED \
					else "Aufgabe gemeistert!"
			_detail.text = TaskResolver.new().describe_learnable(id)
	_content.visible = true
	_badge_content.visible = false
	visible = true
	_fire(big)
	Sfx.play(&"word_mastered" if big else &"task_mastered")
	_pop_in(_content, duration)
	started.emit(duration)
	await _wait(duration)


## Eine Plakette: Medaille, Titel und Detail springen auf, Funken in ihrer Farbe.
func _play_badge(badge: Dictionary) -> void:
	var palette := StringName(badge.get("palette", &"gold"))
	_plate.setup(palette, str(badge.get("mark", "")))
	_badge_title.text = str(badge.get("title", ""))
	_badge_detail.text = str(badge.get("detail", ""))
	_badge_detail.visible = not _badge_detail.text.is_empty()
	_content.visible = false
	_badge_content.visible = true
	visible = true
	Sfx.play(badge.get("sound", &"badge_earned"))
	_pop_in(_badge_content, BADGE_MS)
	started.emit(BADGE_MS)
	# Nach dem Layout messen, ohne die Skalierung von _pop_in.
	await get_tree().process_frame
	var medal := _plate.get_global_transform() * (_plate.size * BadgePlate.DISC_CENTER)
	var unscaled := _badge_content.get_global_transform().affine_inverse() * medal
	_badge_fx.global_position = get_global_transform() * (_badge_content.position + unscaled)
	_badge_fx.modulate = BadgePlate.glow(palette)
	for system in _badge_fx.get_children():
		_emit(system as GPUParticles2D)
	var tree := get_tree()
	var timer := tree.create_timer(BADGE_MS / 1000.0, true)
	_badge_up = true
	# Wie `_wait` endet die Plakette auch, wenn die Feier den Baum verlässt.
	while _badge_up and timer.time_left > 0.0 and is_inside_tree():
		await tree.process_frame
	if not _badge_up and is_inside_tree():
		_pop_tween.kill()
		var fade := create_tween()
		fade.tween_property(_badge_content, "modulate:a", 0.0, SKIP_FADE_S)
		cut_short.emit(maxi(0, roundi((timer.time_left - SKIP_FADE_S) * 1000.0)))
		await fade.finished
	_badge_up = false


## Echtzeit-Wartezeit, die auch in der Baum-Pause läuft (process_always).
func _wait(ms: int) -> void:
	await get_tree().create_timer(ms / 1000.0, true).timeout


## Zündet die Partikel der Feier. Die zweite Funkenwelle und das Ende der Glut hängen an
## eigenen Timern, damit _play nicht auf sie warten muss.
func _fire(big: bool) -> void:
	var prefix := "Word" if big else "Task"
	for child in _origin.get_children():
		if child is GPUParticles2D and child.name.begins_with(prefix) and child != _glitter:
			_emit(child)
	if not big:
		return
	_flash.modulate.a = FLASH_ALPHA
	create_tween().tween_property(_flash, "modulate:a", 0.0, FLASH_FADE_S).set_ease(Tween.EASE_OUT)
	_lightning.play(size.length() / 2.0, WORD_LIGHTNING_MS)
	_embers.emitting = true
	_stop_embers_later()
	_glitter_later()


func _emit(system: GPUParticles2D) -> void:
	system.restart()
	system.emitting = true


func _stop_embers_later() -> void:
	await _wait(WORD_EMBERS_MS)
	_embers.emitting = false


func _glitter_later() -> void:
	await _wait(WORD_GLITTER_DELAY_MS)
	_emit(_glitter)


## „fremdsprachig ↔ deutsch", oder leer, wenn das Lexem nicht geladen ist.
func _word_label(lexeme_id: String) -> String:
	var lex := ContentRegistry.get_entry("lexemes", lexeme_id)
	if lex.is_empty():
		return ""
	return "%s ↔ %s" % [Lexeme.foreign(lex), lex.get("lemma_de", "")]


func _pop_in(content: Control, duration_ms: int) -> void:
	content.pivot_offset = content.size / 2.0
	content.scale = Vector2.ONE * POP_FROM
	content.modulate = Color(1, 1, 1, 0)
	var seconds := duration_ms / 1000.0
	var tw := create_tween()
	_pop_tween = tw
	tw.set_parallel(true)
	tw.tween_property(content, "scale", Vector2.ONE, POP_S).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(content, "modulate:a", 1.0, FADE_IN_S)
	tw.chain().tween_property(content, "modulate:a", 0.0, FADE_OUT_S).set_delay(seconds - POP_S - FADE_OUT_S)
