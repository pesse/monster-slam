class_name ProfilePick
extends Control
## „Wer spielt?": die erste Seite des Start-Screens. Eine Kachel je Profil, das zuletzt
## gespielte ist vorgewählt; darunter legt man ein neues an. Die Seite schaltet selbst nichts
## um, sie meldet nur `picked`.
##
## Mit Server-Spielstand (RemoteSave, ADR 0036) ist ein Profil ein Spielstand-Code: Kacheln
## nur für Codes, die dieser Browser kennt, darunter Code eingeben oder einen neuen holen.
## Dann öffnet RemoteSave das Profil, bevor `picked` kommt.

## Dieses Profil soll spielen (bestehend oder eben angelegt).
signal picked(id: String)

const CARD_SCENE := preload("res://scenes/ui/profile_card.tscn")

@onready var _profiles: HFlowContainer = %Profiles
@onready var _name_input: LineEdit = %NameInput
@onready var _next: Button = %NextButton
@onready var _status: Label = %Status

var _group := ButtonGroup.new()
var _remote := false
var _busy := false
## Eine Bildschirmtastatur geht auf, sobald das Feld den Fokus hat (Tablet im Browser).
var _touch_keyboard := false
## Der eben angelegte Code, bis der Spieler ihn bestätigt hat.
var _new_code := ""
var _new_id := ""


func _ready() -> void:
	_remote = RemoteSave.enabled()
	_name_input.text_submitted.connect(func(_t): _on_create_profile())
	(%AddButton as Button).pressed.connect(_on_create_profile)
	_next.pressed.connect(_on_next)
	if _remote:
		_setup_remote()
	refresh()


func _setup_remote() -> void:
	(%Question as Label).text = "Dein Spielstand"
	_name_input.placeholder_text = "Spielstand-Code"
	(%AddButton as Button).text = "Weiterspielen"
	(%Help as Label).text = "Mit deinem Spielstand-Code spielst du auf jedem Rechner weiter."
	var new_code := %NewCodeButton as Button
	new_code.visible = true
	new_code.pressed.connect(_on_new_code)
	var dialog := %CodeDialog as ConfirmDialog
	dialog.confirmed.connect(_on_code_noted)
	dialog.cancelled.connect(_on_code_noted)
	# Hier, weil die Einstellungen auf dieser Seite nicht aufgehen.
	var offline := %OfflineToggle as CheckBox
	offline.visible = true
	offline.set_pressed_no_signal(UserSettings.offline())
	offline.toggled.connect(func(on: bool) -> void:
		RemoteSave.set_offline(on)
		_show_status(""))
	Hints.attach(offline, "Offline spielen",
			"Der Spielstand bleibt in diesem Browser und geht erst an den Server, wenn du "
			+ "wieder ausschaltest. Weiterspielen geht mit Codes, die hier schon gespielt haben.")
	# Im URL-Feld schreibt die Tastatur nichts von selbst groß und verbessert nichts; beim
	# E-Mail-Typ scheitert Godots setSelectionRange im Browser.
	_name_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		_make_room_for_keyboard()


## Rückt Feld und Meldung unter die Überschrift an den oberen Rand: die Tastatur verdeckt
## die untere Bildhälfte, ohne dass der Browser die Zeichenfläche verkleinert.
func _make_room_for_keyboard() -> void:
	_touch_keyboard = true
	(%Logo as Control).visible = false
	var root := %Root as BoxContainer
	root.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.move_child(%Question, 0)
	root.move_child(%NewRow, 1)
	root.move_child(_status, 2)


## Baut die Kacheln neu (Level und Namen können sich geändert haben), vorgewählt ist das
## aktive Profil.
func refresh() -> void:
	for card in _profiles.get_children():
		_profiles.remove_child(card)
		card.queue_free()
	var active := UserSettings.active_profile()
	for id in UserSettings.profiles():
		if _remote and SaveCode.of_profile(id).is_empty():
			continue
		var card := CARD_SCENE.instantiate() as ProfileCard
		card.setup(id, PlayerLevel.level_of(id))
		card.button_group = _group
		card.button_pressed = id == active
		_profiles.add_child(card)
	_profiles.visible = _profiles.get_child_count() > 0
	_next.visible = _profiles.visible
	_name_input.clear()
	_show_status("")


## Enter reicht, um als der zuletzt Spielende weiterzumachen. Das Feld bekommt den Fokus nicht,
## wenn damit die Bildschirmtastatur aufginge: die öffnet der Browser nur auf ein Tippen.
func focus_next() -> void:
	if _next.visible:
		_next.grab_focus()
	elif not _touch_keyboard:
		_name_input.grab_focus()


func selected() -> String:
	var card := _group.get_pressed_button() as ProfileCard
	if card != null:
		return card.profile_id
	if _profiles.get_child_count() > 0:
		return (_profiles.get_child(0) as ProfileCard).profile_id
	return UserSettings.active_profile()


func _on_next() -> void:
	if _remote:
		_open_remote(selected())
		return
	picked.emit(selected())


func _on_create_profile() -> void:
	if _remote:
		_open_remote(_name_input.text)
		return
	var id := UserSettings.create_profile(_name_input.text)
	if id.is_empty():
		return
	picked.emit(id)


func _open_remote(code: String) -> void:
	if _busy:
		return
	_set_busy(true, "Spielstand wird geladen …")
	var result: Dictionary = await RemoteSave.open(code)
	_set_busy(false)
	if not bool(result.get("ok", false)):
		_show_status(str(result.get("error", "")))
		return
	if bool(result.get("offline", false)):
		push_warning("ProfilePick: Server nicht erreichbar, spiele mit dem Stand dieses Browsers")
	picked.emit(str(result["id"]))


func _on_new_code() -> void:
	if _busy:
		return
	_set_busy(true, "Neuer Spielstand wird angelegt …")
	var result: Dictionary = await RemoteSave.create()
	_set_busy(false)
	if not bool(result.get("ok", false)):
		_show_status(str(result.get("error", "")))
		return
	_new_code = str(result["code"])
	_new_id = str(result["id"])
	(%CodeDialog as ConfirmDialog).inform("Dein Spielstand-Code", _new_code
			+ "\n\nSchreib dir den Code auf, Groß- und Kleinschreibung zählt. Mit ihm spielst du auf jedem Rechner und in "
			+ "jedem Browser weiter. Wer den Code kennt, kann mit deinem Spielstand spielen.",
			"Kopieren und los")


## Der Knopf ist ein Klick des Spielers; nur dann darf der Browser in die Zwischenablage.
func _on_code_noted() -> void:
	if _new_id.is_empty():
		return
	DisplayServer.clipboard_set(_new_code)
	var id := _new_id
	_new_id = ""
	picked.emit(id)


func _set_busy(on: bool, text := "") -> void:
	_busy = on
	for button: Button in [_next, %AddButton, %NewCodeButton]:
		button.disabled = on
	_show_status(text)


func _show_status(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()
