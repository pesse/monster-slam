extends PanelContainer
## Löst nach dem Wellenende die gespielten Aufgaben als Karten-Karussell auf. Erst ein
## automatischer Durchlauf über die durchgelassenen, dann freies Blättern; „Alle anzeigen“
## hängt die richtigen an, „⚑ Melden“ nur mit Rückkanal (ADR 0022). Ohne Durchgelassene oder
## auf dem Rückweg aus dem Ergebnis (Issue #52) ohne Durchlauf. Die Knöpfe haben keinen Fokus;
## Enter drückt „Weiter“, ←/→ blättern.

## Überschrift des Fensters; leer behält die der Szene. Auch zur Laufzeit zu setzen.
@export var title := "":
	set(value):
		title = value
		if is_node_ready() and not value.is_empty():
			_title.text = value
## Ob „Melden“ erscheinen darf; aus, wo es kein Lexem zu melden gibt.
@export var reportable := true
## Längste Standzeit einer Karte im Durchlauf (s); 0 heißt ohne Grenze.
@export var max_hold_time := 0.0

const CARD_SCENE := preload("res://scenes/ui/reveal_card.tscn")
## Zeiten im Durchlauf (s): Karte stehen lassen, Frage lesen, wischen, aufdecken.
const HOLD_TIME := 3.0
const READ_QUESTION_TIME := 0.5
const SWIPE_TIME := 0.35
const REVEAL_TIME := 0.3
## Lange Karten (Buchsätze) stehen länger: über SHORT_TEXT_CHARS Zeichen in Frage und
## Antwort zusammen kommt je READ_CHARS_PER_SECOND Zeichen eine Sekunde dazu.
const SHORT_TEXT_CHARS := 40
const READ_CHARS_PER_SECOND := 15.0
## So lange nach dem Freigeben von „Weiter“ zählt Enter noch nicht, damit das Enter der
## letzten Antwort nicht durchklickt. Variable für Tests.
var enter_grace_ms := 400

var _items: Array = []          # aktuell durchblätterbare Menge (erst nur falsche, dann ggf. alle)
var _leaked: Array = []         # durchgelassene (falsche) Vokabeln — Reihenfolge fürs Autoplay
var _all_ordered: Array = []    # alle: falsche zuerst, dann richtige
var _showing_all: bool = false
var _autoplaying: bool = false  # läuft der Auto-Durchlauf über die durchgelassenen?
var _index: int = 0
var _continue_since_ms: int = 0

@onready var _title: Label = %Title
@onready var _stage: Control = %Stage
@onready var _progress: Label = %Progress
@onready var _prev_btn: Button = %PrevBtn
@onready var _next_btn: Button = %NextBtn
@onready var _show_all_btn: Button = %ShowAllBtn
@onready var _flag_btn: Button = %FlagBtn
@onready var _flag_input: HBoxContainer = %FlagInput
@onready var _flag_comment: LineEdit = %FlagComment
@onready var _flag_submit: Button = %FlagSubmit
@onready var _flag_status: Label = %FlagStatus
@onready var _continue_btn: Button = %ContinueBtn
var _current_card: Control = null


func _ready() -> void:
	if not title.is_empty():
		_title.text = title
	_prev_btn.pressed.connect(func(): _goto(_index - 1))
	_next_btn.pressed.connect(func(): _goto(_index + 1))
	_show_all_btn.pressed.connect(_on_show_all)
	_flag_btn.pressed.connect(_on_flag_toggle)
	_flag_submit.pressed.connect(_on_flag_submit)
	_flag_comment.text_submitted.connect(func(_t): _on_flag_submit())


## Awaitbar: zeigt das Karussell und kehrt zurück, wenn der Spieler „Weiter“ klickt. Je Eintrag:
## {"prompt", "answers", "lexeme_type", "task_type", "source_id", "learnable_id", "leaked"},
## beim Fachbegriff statt der Wortart "ask" und "source" (RevealCard.setup).
## `again`: der Rückweg aus dem Ergebnis, ohne Durchlauf.
func play(played: Array, again := false) -> void:
	if played.is_empty():
		return
	_leaked = played.filter(func(t): return bool(t.get("leaked", false)))
	var correct := played.filter(func(t): return not bool(t.get("leaked", false)))
	_all_ordered = _leaked + correct
	_showing_all = false
	_index = 0
	_reset_flag_ui()
	_apply_report_gate()
	visible = true
	_prev_btn.disabled = true
	_next_btn.disabled = true
	_continue_btn.disabled = true
	_flag_btn.disabled = true
	_update_show_all()
	# Ein Frame, damit die Bühne ihre echte Größe hat (für die Wisch-Distanz).
	await get_tree().process_frame

	if _leaked.is_empty():
		# Perfekte Welle: keine Animation, direkt alle frei durchblättern.
		_showing_all = true
		_items = _all_ordered
		_index = 0
		_place_card(0, true, false)
	elif again:
		_items = _leaked
		_place_card(0, true, false)
	else:
		_items = _leaked
		_autoplaying = true
		await _autoplay()
		_autoplaying = false

	_continue_btn.disabled = false
	_continue_since_ms = Time.get_ticks_msec()
	_flag_btn.disabled = false
	_update_nav()
	_update_show_all()
	await _continue_btn.pressed
	hide_reveal()


## `_input`, weil die Knöpfe keinen Fokus haben. ←/→ drücken die Pfeilknöpfe, solange die
## frei sind; gehaltene Tasten blättern weiter.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _flag_comment.has_focus():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	var arrow := {KEY_LEFT: _prev_btn, KEY_RIGHT: _next_btn}.get(key.keycode) as Button
	if arrow != null:
		if not arrow.disabled:
			accept_event()
			arrow.pressed.emit()
		return
	if key.echo or _continue_btn.disabled or not key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		return
	if Time.get_ticks_msec() - _continue_since_ms < enter_grace_ms:
		return
	accept_event()
	_continue_btn.pressed.emit()


func hide_reveal() -> void:
	visible = false
	if is_instance_valid(_current_card):
		_current_card.queue_free()
		_current_card = null


## Spielt die durchgelassenen Karten einmal durch; gezählt an `_leaked`, weil „Alle
## anzeigen“ `_items` währenddessen verlängern kann.
func _autoplay() -> void:
	for i in _leaked.size():
		_index = i
		_update_progress()
		_place_card(i, false, true)         # Frage sichtbar, Lösung verdeckt, off-screen rechts
		await _swipe_in()
		await get_tree().create_timer(READ_QUESTION_TIME, false).timeout
		await _reveal_solution()
		var hold := hold_time(_leaked[i])
		if max_hold_time > 0.0:
			hold = minf(hold, max_hold_time)
		await get_tree().create_timer(hold, false).timeout
		if i < _leaked.size() - 1:
			await _swipe_out()


## Wie lange die aufgedeckte Karte im Durchlauf steht (s), nach der Länge von Frage und
## erster Antwort.
static func hold_time(item: Dictionary) -> float:
	var answers: Array = item.get("answers", [])
	var chars := str(item.get("prompt", "")).length() \
			+ (str(answers[0]).length() if not answers.is_empty() else 0)
	return HOLD_TIME + maxf(0.0, chars - SHORT_TEXT_CHARS) / READ_CHARS_PER_SECOND


## Baut die Karte für `index` und hängt sie in die Bühne. `offscreen` platziert sie
## rechts außerhalb (für den Einwisch), sonst zentriert bei x=0.
func _place_card(index: int, revealed: bool, offscreen: bool) -> void:
	if is_instance_valid(_current_card):
		_current_card.queue_free()
	var w := _stage.size.x
	var card := CARD_SCENE.instantiate() as RevealCard
	_stage.add_child(card)                 # zuerst in den Baum -> onready-Knoten stehen
	card.set_width(w)                      # vor setup(): die langen Zeilen brechen sofort um
	card.setup(_items[index], revealed)
	card.size = Vector2(w, _stage.size.y)
	card.position = Vector2(w if offscreen else 0.0, 0.0)
	_current_card = card


func _swipe_in() -> void:
	var tw := create_tween()
	tw.tween_property(_current_card, "position:x", 0.0, SWIPE_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished


func _swipe_out() -> void:
	var card := _current_card
	var tw := create_tween()
	tw.tween_property(card, "position:x", -_stage.size.x, SWIPE_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished


func _reveal_solution() -> void:
	if not is_instance_valid(_current_card):
		return
	var sol := (_current_card as RevealCard).solution()
	sol.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(sol, "modulate:a", 1.0, REVEAL_TIME)
	await tw.finished


## Springt zur Karte, vollständig aufgelöst.
func _goto(index: int) -> void:
	_index = clampi(index, 0, _items.size() - 1)
	_place_card(_index, true, false)
	_reset_flag_ui()
	_update_nav()


## „Alle anzeigen“: erweitert die Menge auf alle gespielten (falsche zuerst) und blendet
## sich aus. Im Durchlauf bleiben die Pfeile gesperrt.
func _on_show_all() -> void:
	_showing_all = true
	_items = _all_ordered
	if _autoplaying:
		_update_progress()
	else:
		_reset_flag_ui()
		_update_nav()
	_update_show_all()


func _update_show_all() -> void:
	_show_all_btn.visible = _all_ordered.size() > _leaked.size() and not _showing_all
	_show_all_btn.disabled = false


func _update_nav() -> void:
	_prev_btn.disabled = _index <= 0
	_next_btn.disabled = _index >= _items.size() - 1
	# Flaggen nur möglich, wenn die Vokabel ein Quell-Lexem trägt.
	_flag_btn.disabled = _current_item_source_id().is_empty()
	_update_progress()


func _update_progress() -> void:
	_progress.text = "Karte %d / %d" % [_index + 1, _items.size()]


# --- Flaggen -----------------------------------------------------------------

## Ohne Rückkanal oder ohne Meldbares erscheint „Melden“ nicht.
func _apply_report_gate() -> void:
	_flag_btn.visible = reportable and ReportService.can_report()


func _current_item_source_id() -> String:
	if _index < 0 or _index >= _items.size():
		return ""
	return String(_items[_index].get("source_id", ""))


func _reset_flag_ui() -> void:
	_flag_input.visible = false
	_flag_comment.text = ""
	_flag_status.text = ""


## „⚑ Melden“: klappt das Kommentarfeld auf und zu.
func _on_flag_toggle() -> void:
	_flag_input.visible = not _flag_input.visible
	_flag_status.text = ""
	if _flag_input.visible:
		_flag_comment.grab_focus()


func _on_flag_submit() -> void:
	var comment := _flag_comment.text.strip_edges()
	if comment.is_empty():
		_flag_status.text = "Bitte einen Kommentar eingeben."
		return
	var item: Dictionary = _items[_index]
	var source_id := String(item.get("source_id", ""))
	if source_id.is_empty():
		_flag_status.text = "Kein Lexem zum Melden."
		return
	# Profilnummer ohne Namen (ADR 0022).
	var ok := ContentRegistry.flag_lexeme(source_id, comment,
			String(item.get("learnable_id", "")), UserSettings.stats_id())
	if not ok:
		_flag_status.text = "Melden fehlgeschlagen (siehe Log)."
		return
	_flag_input.visible = false
	_flag_comment.text = ""
	_flag_status.text = "✔ Gemeldet: %s" % String(item.get("prompt", ""))
	# Lokal gemeldet ist sie schon; scheitert der Versand, geht sie beim nächsten Start mit.
	if not await ReportService.send_pending(true):
		_flag_status.text = "⚑ Gemerkt — Versand später (%s)" % ReportService.error
