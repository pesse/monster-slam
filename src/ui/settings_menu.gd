extends Control
## Einstellungs-Fenster mit den Reitern „Profil" (Name, Schwierigkeit, Tempo, Grafik,
## Menügröße, Spielstand, Verbindung, Reset), „Audio" (Lautstärken, Musik-Set), „Melden" (Rückkanal, ADR 0022) und „Protokoll"
## (TraceLog). Öffnet über `SettingsOverlay`; die Reiter sind Knöpfe über
## gestapelten Seiten, damit das Fenster seine Größe behält. Hier wird nur bedient und
## angezeigt; das aktive Profil wird nur umbenannt, nicht gewechselt.

## Aufblenden des Fensters (s).
const FADE_IN := 0.15
const TRACE_ROW_SCENE := preload("res://scenes/ui/trace_row.tscn")
const MUSIC_SET_CHOICE_SCENE := preload("res://scenes/ui/music_set_choice.tscn")
## Höchstzahl der im Reiter „Protokoll" gezeigten Ereignisse.
const TRACE_SHOWN := 200

## Ein gelesenes Archiv, das auf die Rückfrage „Laden?" wartet.
var _import_pending := {}

## Das Fenster will zu; wer es geöffnet hat, nimmt es weg.
signal closed()
## Der Lernstand ist zurückgesetzt oder ein Spielstand geladen.
signal progress_replaced()

## Warum der Spielstand in einem Lauf gesperrt ist.
const RUN_LOCK := "Gesperrt, solange ein Kampf läuft – beende ihn zuerst."

## Läuft dahinter ein Kampf? Vor dem Einhängen setzen.
var in_run := false

@onready var _rename_input: LineEdit = %RenameInput
@onready var _diff_buttons: Array = %DiffRow.get_children()
@onready var _speed_slider: HSlider = %SpeedSlider
@onready var _speed_label: Label = %SpeedLabel
@onready var _standstill: CheckBox = %StandstillToggle
@onready var _music_slider: HSlider = %MusicSlider
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _muffle_toggle: CheckBox = %MuffleToggle
@onready var _set_row: HFlowContainer = %SetRow
@onready var _reset_confirm: ConfirmDialog = %ResetDialog
@onready var _import_confirm: ConfirmDialog = %ImportDialog
@onready var _save_status: Label = %SaveStatus
@onready var _flag_list: VBoxContainer = %FlagList
@onready var _flag_scroll: ScrollContainer = %FlagScroll
@onready var _report_status: Label = %ReportStatus
@onready var _trace_toggle: CheckBox = %TraceToggle
@onready var _trace_path: Label = %TracePath
@onready var _trace_status: Label = %TraceStatus
@onready var _trace_open: Button = %TraceOpen
@onready var _trace_clear: Button = %TraceClear
@onready var _trace_list: VBoxContainer = %TraceList
## Reiter → Abschnitt im Handbuch: das „?“ im Titelband führt zum offenen Reiter.
@onready var _handbook_sections := {
	%ProfileTab: "Reiter „Profil“",
	%SoundTab: "Reiter „Audio“",
	%ReportTab: "Reiter „Melden“",
	%TraceTab: "Reiter „Protokoll“",
}
## Reiter → Seite, in der Reihenfolge der Knöpfe.
@onready var _pages := {
	%ProfileTab: %ProfilePage,
	%SoundTab: %SoundPage,
	%ReportTab: %ReportPage,
	%TraceTab: %TracePage,
}


func _ready() -> void:
	(%CloseButton as BaseButton).pressed.connect(close)
	Hints.attach(%CloseButton as Control, "Schließen", "", "Esc")
	for tab: Button in _pages:
		tab.toggled.connect(func(on: bool) -> void:
			if on:
				_show_page(tab))
	_rename_input.text_submitted.connect(func(_t): _on_rename_profile())
	(%RenameButton as Button).pressed.connect(_on_rename_profile)
	# Knopf i in DiffRow ist Stufe i + 1.
	for i in _diff_buttons.size():
		(_diff_buttons[i] as Button).pressed.connect(_on_difficulty_pressed.bind(i + 1))
	_speed_slider.value_changed.connect(_on_speed_changed)
	_standstill.toggled.connect(func(on: bool) -> void: UserSettings.set_typing_standstill(on))
	_music_slider.value_changed.connect(_on_music_volume_changed)
	_sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	_muffle_toggle.toggled.connect(func(on: bool) -> void: UserSettings.set_typing_music_muffle(on))
	# Zum Abhören des neuen Pegels; bei jedem Schritt wäre es ein Geknatter.
	_sfx_slider.drag_ended.connect(func(_changed: bool) -> void: Sfx.play(&"monster_kill"))
	_build_set_choices()
	(%GraphicsFine as Button).pressed.connect(_on_graphics_pressed.bind(GraphicsQuality.Level.FINE))
	(%GraphicsMedium as Button).pressed.connect(_on_graphics_pressed.bind(GraphicsQuality.Level.MEDIUM))
	(%GraphicsFast as Button).pressed.connect(_on_graphics_pressed.bind(GraphicsQuality.Level.FAST))
	(%UiSizeSmall as Button).pressed.connect(_on_ui_size_pressed.bind(UiScale.Size.SMALL))
	(%UiSizeMedium as Button).pressed.connect(_on_ui_size_pressed.bind(UiScale.Size.MEDIUM))
	(%UiSizeLarge as Button).pressed.connect(_on_ui_size_pressed.bind(UiScale.Size.LARGE))
	var fullscreen := %FullscreenToggle as CheckBox
	fullscreen.toggled.connect(UserSettings.set_fullscreen)
	fullscreen.disabled = not UserSettings.can_fullscreen()
	if fullscreen.disabled:
		Hints.attach(fullscreen, "Vollbild", "Nicht im Editor eingebettet — dort gibt es nur das Fenster.")
	else:
		Hints.attach(fullscreen, "Vollbild", "", "F11 oder Alt+Enter")
	# Auch F11 und das Betriebssystem schalten um; die Checkbox zeigt, was das Fenster ist.
	get_tree().root.size_changed.connect(_refresh_fullscreen)
	(%ResetButton as Button).pressed.connect(func(): _reset_confirm.ask(
			"Fortschritt zurücksetzen?",
			"Der Lernstand aller Aufgaben dieses Profils geht verloren. Gold, Erfahrung und "
			+ "Fähigkeiten bleiben.", "Zurücksetzen"))
	_reset_confirm.confirmed.connect(_on_reset_confirmed)
	(%SaveExport as Button).pressed.connect(_on_save_export)
	(%SaveImport as Button).pressed.connect(_on_save_import)
	_import_confirm.confirmed.connect(_on_import_confirmed)
	_import_confirm.cancelled.connect(func() -> void: _import_pending = {})
	Hints.attach(%SaveExport as Control, "Spielstand sichern",
			"Legt den Spielstand dieses Profils als Datei ab.", "die Sicherungen nach jeder Welle gibt es trotzdem")
	Hints.attach(%SaveImport as Control, "Spielstand laden",
			"Spielt eine gesicherte Datei in dieses Profil ein. Vorher zeigt das Spiel, was darin steht.")
	ReportService.changed.connect(_refresh_report)
	if RemoteSave.enabled():
		_setup_offline()
	_trace_toggle.toggled.connect(_on_trace_toggled)
	_trace_open.pressed.connect(_on_trace_open)
	_trace_clear.pressed.connect(_on_trace_clear)
	Hints.attach(_trace_toggle, "Ereignis-Protokoll",
			"Schreibt jede erschienene Aufgabe und jede Eingabe mit — die Grundlage, "
			+ "auf der sich hinterher sagen lässt, was passiert ist.",
			"bleibt auf diesem Rechner")
	Hints.attach(_trace_open, "Ordner öffnen", "zeigt die Protokolldatei im Dateimanager")
	Hints.attach(_trace_clear, "Protokoll leeren", "löscht beide Dateien; das laufende Spiel schreibt danach neu")
	if in_run:
		_lock_savegame()
	_refresh()
	modulate.a = 0.0
	# Die Zeitlupe dahinter kann time_scale auf 0 halten.
	create_tween().set_ignore_time_scale().tween_property(self, "modulate:a", 1.0, FADE_IN)
	(%ProfileTab as Control).grab_focus.call_deferred()


func close() -> void:
	closed.emit()


## Steht eine Rückfrage offen?
func is_asking() -> bool:
	return _reset_confirm.visible or _import_confirm.visible


func _lock_savegame() -> void:
	(%ResetButton as Button).disabled = true
	(%SaveImport as Button).disabled = true
	(%ResetNote as Label).text = RUN_LOCK
	(%SaveNote as Label).text = "„Laden…“: %s „Sichern…“ legt den Stand der letzten " % RUN_LOCK \
			+ "geschafften Welle als Datei ab."


func _unhandled_input(event: InputEvent) -> void:
	# Die Rückfrage fängt ihr Escape selbst (`ConfirmDialog._input`) und kommt hier nicht an.
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _show_page(tab: Button) -> void:
	for each: Button in _pages:
		(_pages[each] as Control).visible = each == tab
	(%HandbookLink as HandbookLink).section = _handbook_sections[tab]


func _refresh() -> void:
	_refresh_name()
	_refresh_difficulty()
	_refresh_speed()
	_refresh_graphics()
	_refresh_ui_size()
	_refresh_fullscreen()
	_refresh_sound()
	_refresh_report()
	_refresh_trace()
	_refresh_offline()


## Nur mit Server-Spielstand (Browser): der Offline-Modus und was noch nicht gesendet ist.
func _setup_offline() -> void:
	for node: Control in [%OfflineRule, %OfflineLabel, %OfflineToggle, %OfflineNote, %OfflineStatus]:
		node.visible = true
	(%OfflineToggle as CheckBox).toggled.connect(RemoteSave.set_offline)
	RemoteSave.pending_changed.connect(_refresh_offline)


func _refresh_offline() -> void:
	if not RemoteSave.enabled():
		return
	(%OfflineToggle as CheckBox).set_pressed_no_signal(UserSettings.offline())
	var id := UserSettings.active_profile()
	var status := %OfflineStatus as Label
	if SaveCode.of_profile(id).is_empty():
		status.text = ""
	elif RemoteSave.unsent(id):
		status.text = "Spielstand: nicht gesendet"
	else:
		status.text = "Spielstand: beim Server"
	status.visible = not status.text.is_empty()


func _refresh_name() -> void:
	_rename_input.text = UserSettings.display_name()
	var code := SaveCode.pretty(SaveCode.of_profile(UserSettings.active_profile()))
	if not code.is_empty():
		_show_save_code(code)


## Ein Code-Profil (ADR 0036) zeigt seinen Code neben dem Namen und speichert auf dem
## Server; das Sichern als Datei gibt es dort nicht.
func _show_save_code(code: String) -> void:
	var profile := "Window/Layout/Content/Body/Pages/ProfilePage/Gutter/Profile/"
	(get_node(profile + "NameNote") as Label).text = "Der Name bleibt in diesem Browser und geht " \
			+ "nicht an den Server. Ohne Namen steht hier und im Spiel dein Code."
	_rename_input.text = UserSettings.own_name()
	_rename_input.placeholder_text = code
	(%CodeInput as LineEdit).text = code
	for node: Control in [%CodeLabel, %CodeInput, %CodeNote, %CodeRule]:
		node.visible = true
	for node in ["SaveLabel", "SaveRow", "SaveNote", "SaveStatus"]:
		(get_node(profile + node) as Control).visible = false


func _refresh_difficulty() -> void:
	var current := UserSettings.default_difficulty()
	for i in _diff_buttons.size():
		(_diff_buttons[i] as Button).set_pressed_no_signal(i + 1 == current)


## Ohne `value_changed`, sonst speicherte jedes _refresh die Einstellung erneut.
func _refresh_speed() -> void:
	var value := UserSettings.base_speed()
	_speed_slider.set_value_no_signal(value)
	_update_speed_label(value)
	_standstill.set_pressed_no_signal(UserSettings.typing_standstill())


func _refresh_graphics() -> void:
	var level := UserSettings.graphics_quality()
	(%GraphicsFine as Button).set_pressed_no_signal(level == GraphicsQuality.Level.FINE)
	(%GraphicsMedium as Button).set_pressed_no_signal(level == GraphicsQuality.Level.MEDIUM)
	(%GraphicsFast as Button).set_pressed_no_signal(level == GraphicsQuality.Level.FAST)


func _refresh_ui_size() -> void:
	var chosen := UserSettings.ui_size()
	(%UiSizeSmall as Button).set_pressed_no_signal(chosen == UiScale.Size.SMALL)
	(%UiSizeMedium as Button).set_pressed_no_signal(chosen == UiScale.Size.MEDIUM)
	(%UiSizeLarge as Button).set_pressed_no_signal(chosen == UiScale.Size.LARGE)


func _refresh_fullscreen() -> void:
	(%FullscreenToggle as CheckBox).set_pressed_no_signal(UserSettings.window_is_fullscreen())


func _update_speed_label(value: float) -> void:
	_speed_label.text = "%d %%" % int(round(value * 100.0))


# --- Reiter „Audio" -------------------------------------------------------------

## Ein Knopf je Musik-Set; die Zahl steht beim Öffnen fest.
func _build_set_choices() -> void:
	var group := ButtonGroup.new()
	for music_set in Music.sets():
		var choice: Button = MUSIC_SET_CHOICE_SCENE.instantiate()
		choice.text = music_set.title
		choice.button_group = group
		choice.set_meta(&"set_id", music_set.id)
		choice.pressed.connect(_on_music_set_pressed.bind(music_set.id))
		_set_row.add_child(choice)


## Ohne `value_changed`, sonst speicherte jedes _refresh die Lautstärke erneut.
func _refresh_sound() -> void:
	_music_slider.set_value_no_signal(UserSettings.music_volume())
	_sfx_slider.set_value_no_signal(UserSettings.sfx_volume())
	_muffle_toggle.set_pressed_no_signal(UserSettings.typing_music_muffle())
	_update_volume_labels()
	var chosen := Music.music_set(UserSettings.music_set())
	for choice: Button in _set_row.get_children():
		choice.set_pressed_no_signal(chosen != null and choice.get_meta(&"set_id") == chosen.id)


func _update_volume_labels() -> void:
	(%MusicLabel as Label).text = "%d %%" % int(round(_music_slider.value * 100.0))
	(%SfxLabel as Label).text = "%d %%" % int(round(_sfx_slider.value * 100.0))


func _on_music_volume_changed(value: float) -> void:
	UserSettings.set_music_volume(value)
	Sfx.apply_volumes()
	_update_volume_labels()


func _on_sfx_volume_changed(value: float) -> void:
	UserSettings.set_sfx_volume(value)
	Sfx.apply_volumes()
	_update_volume_labels()


func _on_music_set_pressed(id: StringName) -> void:
	UserSettings.set_music_set(id)
	Music.refresh()


## Reiter „Melden": Zustand des Rückkanals oben, die eigenen Meldungen darunter.
func _refresh_report() -> void:
	_refresh_report_status()
	_refresh_flags()


func _refresh_report_status() -> void:
	if not ReportService.can_report():
		_report_status.text = "Diese Fassung hat keinen Rückkanal — Melden ist aus."
		return
	if ReportService.state == ReportService.State.ERROR:
		_report_status.text = "⚠ %s" % ReportService.error
		return
	var open := ReportService.pending_count()
	if open > 0:
		_report_status.text = "%d Meldung(en) warten auf den Versand." % open
	else:
		_report_status.text = "✔ Melden ist eingeschaltet."


## Zeigt die gemeldeten Lexeme mit Kommentar und Versandstand; ohne Rückkanal keine Liste.
func _refresh_flags() -> void:
	for child in _flag_list.get_children():
		child.queue_free()
	_flag_scroll.visible = ReportService.can_report()
	if not _flag_scroll.visible:
		return
	var flagged := ContentRegistry.flagged_lexemes()
	if flagged.is_empty():
		var empty := Label.new()
		empty.theme_type_variation = &"Caption"
		empty.text = "Keine Meldungen."
		_flag_list.add_child(empty)
		return
	for entry in flagged:
		# Die alten Zeilen sind erst am Frame-Ende weg — gezählt wird deshalb die Liste.
		if entry != flagged[0]:
			var rule := HSeparator.new()
			rule.theme_type_variation = &"StatRule"
			_flag_list.add_child(rule)
		var box := VBoxContainer.new()
		box.theme_type_variation = &"Tight"
		_flag_list.add_child(box)
		var type_key := String(entry.get("type", ""))
		var type_label := String(WordTypePalette.LABELS.get(type_key, type_key))
		var header := Label.new()
		header.theme_type_variation = &"StatSubline"
		header.text = "%s → %s  ·  %s" % [
			str(entry.get("lemma_de", "")), Lexeme.foreign(entry), type_label]
		box.add_child(header)
		var flag: Dictionary = entry.get("flag", {})
		var comment := Label.new()
		comment.theme_type_variation = &"Caption"
		# ✔ versandt, ⚑ noch offen.
		var mark := "✔" if bool(flag.get("sent", false)) else "⚑"
		comment.text = "%s %s" % [mark, str(flag.get("comment", ""))]
		comment.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(comment)


func _on_rename_profile() -> void:
	var name := _rename_input.text.strip_edges()
	# Ein geleertes Feld gibt einem Code-Profil seinen Code als Namen zurück.
	if name.is_empty():
		name = SaveCode.pretty(SaveCode.of_profile(UserSettings.active_profile()))
	UserSettings.set_display_name(name)
	_refresh()


func _on_difficulty_pressed(level: int) -> void:
	UserSettings.set_default_difficulty(level)
	_refresh_difficulty()


func _on_graphics_pressed(level: GraphicsQuality.Level) -> void:
	UserSettings.set_graphics_quality(level)


func _on_ui_size_pressed(chosen: UiScale.Size) -> void:
	UserSettings.set_ui_size(chosen)


func _on_speed_changed(value: float) -> void:
	UserSettings.set_base_speed(value)
	_update_speed_label(value)


func _on_reset_confirmed() -> void:
	PlayerProgress.reset()
	# Die einzige Stelle, an der der Lernstand schrumpfen darf (SaveGuard).
	SaveCoordinator.commit("progress_reset", [""])
	progress_replaced.emit()
	_refresh()


# --- Spielstand sichern und laden (ADR 0024) ---------------------------------

## Speichert und schreibt die neueste Sicherung als Datei. Ein gesperrtes Profil speichert
## nicht und ein laufender Kampf nur an seiner Wellengrenze; dann geht die letzte gute hinaus.
func _on_save_export() -> void:
	if not in_run:
		SaveCoordinator.commit("export")
	var generation := SaveCoordinator.latest_generation(UserSettings.active_profile())
	if generation.is_empty():
		_save_status.text = "Noch nichts zu sichern – erst eine Welle spielen."
		return
	var name := SaveArchive.suggested_name(UserSettings.display_name(), int(Time.get_unix_time_from_system()))
	if _native_file_dialog():
		DisplayServer.file_dialog_show("Spielstand sichern", _documents(), name, false,
				DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.zip ; Spielstand"]),
				func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
					if ok and not paths.is_empty():
						_export_to.call_deferred(paths[0], generation))
		return
	_export_to(_fallback_dir().path_join(name), generation)
	OS.shell_open(_fallback_dir())


func _export_to(path: String, generation: Dictionary) -> void:
	if not path.get_extension().to_lower() == "zip":
		path += ".zip"
	var err := SaveArchive.write(path, generation, UserSettings.display_name())
	_save_status.text = ("Gesichert: %s" % path) if err == OK \
			else "Sichern hat nicht geklappt (Fehler %d)." % err


func _on_save_import() -> void:
	if _native_file_dialog():
		DisplayServer.file_dialog_show("Spielstand laden", _documents(), "", false,
				DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.zip ; Spielstand"]),
				func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
					if ok and not paths.is_empty():
						_check_import.call_deferred(paths[0]))
		return
	# Ohne Dateidialog: die neueste Datei im Ordner „Monster Slam“ unter Dokumente.
	var newest := ""
	var dir := _fallback_dir()
	for name in DirAccess.get_files_at(dir):
		var path := dir.path_join(name)
		if name.get_extension().to_lower() == "zip" and (newest.is_empty()
				or FileAccess.get_modified_time(path) > FileAccess.get_modified_time(newest)):
			newest = path
	if newest.is_empty():
		_save_status.text = "Leg die Datei in den Ordner %s und klick noch einmal auf „Laden…“." % dir
		OS.shell_open(dir)
		return
	_check_import(newest)


## Liest das Archiv und fragt mit dem, was darin steht.
func _check_import(path: String) -> void:
	var archive := SaveArchive.read(path)
	if not str(archive["error"]).is_empty():
		_save_status.text = str(archive["error"])
		return
	_import_pending = archive
	var seen := SaveArchive.preview(archive)
	var facts: Array = [str(seen["name"]) if not str(seen["name"]).is_empty() else "ohne Namen"]
	if seen.has("total_xp"):
		facts.append("Level %d" % Experience.level_for(int(seen["total_xp"])))
	if seen.has("gold"):
		facts.append("%d Gold" % int(seen["gold"]))
	facts.append("gesichert am %s" % SaveNotices.date(int(seen["saved_at"])))
	var rest := "" if (seen["parts"] as Array).size() >= SaveCoordinator.PROFILE_SUFFIXES.size() \
			else " Alles andere bleibt, wie es ist."
	_import_confirm.ask("Spielstand laden?",
			"In der Datei: %s.\n" % ", ".join(facts)
			+ "Sie enthält: %s.\n\n" % SaveNotices.part_names(seen["parts"])
			+ "Diese Teile des Spielstands von %s werden dadurch ersetzt.%s Der bisherige " \
					% [UserSettings.display_name(), rest]
			+ "Stand bleibt in den Sicherungen.",
			"Laden", "Abbrechen")


func _on_import_confirmed() -> void:
	if _import_pending.is_empty():
		return
	var files := SaveArchive.files_for(_import_pending["data"], UserSettings.active_profile())
	_import_pending = {}
	_save_status.text = "Spielstand geladen." if SaveCoordinator.import_files(files) \
			else "Laden hat nicht geklappt – der bisherige Stand liegt in den Sicherungen."
	progress_replaced.emit()
	_refresh()


func _native_file_dialog() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)


func _documents() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)


func _fallback_dir() -> String:
	var dir := _documents().path_join("Monster Slam")
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


# --- Reiter „Protokoll" -------------------------------------------------------

func _refresh_trace() -> void:
	# Ohne Signal: _refresh_trace() läuft auch aus dem toggled-Handler.
	_trace_toggle.set_pressed_no_signal(UserSettings.trace_enabled())
	_trace_path.text = ProjectSettings.globalize_path(TraceLog.path())
	var bytes := TraceLog.size_bytes()
	_trace_clear.disabled = bytes == 0
	_refresh_trace_list()
	if bytes == 0:
		_trace_status.text = "noch nichts aufgezeichnet"
		return
	_trace_status.text = "aufgezeichnet: %s" % String.humanize_size(bytes)


## Die letzten Einträge, neueste oben.
func _refresh_trace_list() -> void:
	for child in _trace_list.get_children():
		child.queue_free()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	for entry in TraceView.rows(TraceLog.recent(TRACE_SHOWN), bias):
		var row: TraceRow = TRACE_ROW_SCENE.instantiate()
		_trace_list.add_child(row)
		row.setup(entry)


func _on_trace_toggled(pressed: bool) -> void:
	UserSettings.set_trace_enabled(pressed)
	TraceLog.set_enabled(pressed)
	_refresh_trace()


func _on_trace_open() -> void:
	# Der Ordner, nicht die Datei: für .jsonl gibt es nicht überall ein Programm.
	OS.shell_open(ProjectSettings.globalize_path(TraceLog.LOG_DIR))


func _on_trace_clear() -> void:
	TraceLog.clear()
	_refresh_trace()
