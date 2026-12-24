extends Node
## Autoload `RemoteSave`: der Spielstand der Browser-Fassung auf dem Server (ADR 0036).
## Ein Spielstand-Code (SaveCode) ist das Profil. Nach jedem Commit des SaveCoordinator
## geht die neueste Sicherung des Profils an den Spielstand-Endpunkt; beim Öffnen eines
## Codes kommt ein neuerer Serverstand über `SaveCoordinator.import_files` herein. Der
## lokale Stand bleibt der Zwischenspeicher: ohne Netz oder im Offline-Modus
## (`UserSettings.offline`, ADR 0041) wird weitergespielt und später gesendet. Aus, wo kein
## Endpunkt bekannt ist (Desktop, Tests).

## Ein Profil hat jetzt ungesendete Stände oder keine mehr, oder der Offline-Modus wechselte.
signal pending_changed()

## Pfad des Endpunkts, aufgelöst gegen die Adresse der Spielseite.
const DEFAULT_PATH := "/spielstand/spielstand.php"
const PATH_SETTING := "monster_slam/remote_save/path"
const STATE_PATH := "user://remote_save.cfg"
const TIMEOUT_SECONDS := 20.0
const MAX_RESPONSE_BYTES := 16 * 1024 * 1024
## Wartezeit nach einem Commit, bevor gesendet wird (s): fasst kurz aufeinanderfolgende zusammen.
const SEND_DELAY := 2.0
## Nach einem Netzfehler (s).
const RETRY_DELAY := 30.0

const MESSAGES := {
	"network": "Der Server ist gerade nicht erreichbar. Bitte gleich noch einmal versuchen.",
	"unknown": "Diesen Code kennt der Server nicht. Groß- und Kleinschreibung zählt.",
	"bad_code": "Ein Spielstand-Code hat 10 Zeichen, etwa y82Kb-Q9xHm. Groß- und Kleinschreibung zählt.",
	"rate_limited": "Zu viele Versuche aus diesem Netz. Bitte später noch einmal.",
	"quota": "Der Server nimmt gerade keine neuen Spielstände an.",
	"damaged": "Der Spielstand auf dem Server ist beschädigt.",
	"newer": "Der Spielstand stammt aus einer neueren Fassung des Spiels. Bitte die Seite neu laden.",
	"offline": "Der Offline-Modus ist an. Dafür braucht es den Server.",
}

## Volle Adresse des Endpunkts; leer = aus.
var endpoint := ""
## Tests setzen einen eigenen Pfad.
var state_path := STATE_PATH
## Woher Offline-Modus und Profilliste kommen; Tests setzen eine eigene Instanz.
var settings: Node

## [synced] <id>=Stand des Servers beim letzten Abgleich, [dirty] <id>=true, wenn seither
## lokal gespeichert wurde.
var _state := ConfigFile.new()
var _timer: Timer
var _sending := false
var _importing := false
## Zählt Commits, damit ein Commit während einer Sendung das Profil nicht als sauber verliert.
var _commits := 0


func _ready() -> void:
	if settings == null:
		settings = UserSettings
	endpoint = _resolve_endpoint()
	_state.load(state_path)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_flush)
	add_child(_timer)
	SaveCoordinator.committed.connect(_on_committed)


func enabled() -> bool:
	return not endpoint.is_empty()


## Hat das Profil Stände, die der Server noch nicht kennt?
func unsent(id: String) -> bool:
	return _dirty(id)


## Schaltet den Offline-Modus; beim Ausschalten geht sofort hinaus, was liegen blieb.
func set_offline(on: bool) -> void:
	settings.set_offline(on)
	pending_changed.emit()
	if not on:
		_flush()


## Legt beim Server einen neuen Code an und macht ihn zum aktiven Profil.
## {"ok": bool, "id": player_id, "code": "y82Kb-Q9xHm", "error": Satz}
func create() -> Dictionary:
	var answer := await _call({"action": "create"})
	if not bool(answer.get("ok", false)):
		return _fail(answer)
	var code := SaveCode.normalize(str(answer.get("code", "")))
	if code.is_empty():
		return _fail({"error": "server_error"})
	var id := _adopt(code)
	_set_state(id, 0, false)
	return {"ok": true, "id": id, "code": SaveCode.pretty(code)}


## Öffnet den Spielstand zu `text` (Code oder player_id): holt den Serverstand, macht das
## Profil aktiv und gleicht ab. Ohne Netz geht ein hier schon bekanntes Profil offline auf.
## {"ok": bool, "id": player_id, "offline": bool, "error": Satz}
func open(text: String) -> Dictionary:
	var code := SaveCode.normalize(text)
	if code.is_empty():
		return _fail({"error": "bad_code"})
	var id := SaveCode.profile_id(code)
	var answer := await _call({"action": "load", "code": code})
	if not bool(answer.get("ok", false)):
		if answer.get("error") in ["network", "offline"] and id in UserSettings.profiles():
			UserSettings.set_active_profile(id)
			if answer.get("error") == "network":
				_schedule(RETRY_DELAY)
			return {"ok": true, "id": id, "offline": true}
		return _fail(answer)
	var files := decode_files(answer.get("files", {}))
	if not str(files.get("error", "")).is_empty():
		return _fail(files)
	_adopt(code)
	await _reconcile(id, int(answer.get("generation", 0)), files["data"])
	return {"ok": true, "id": id, "offline": false}


## Was beim Öffnen zu tun ist. `synced` -1: hier nie abgeglichen.
##   "import": Serverstand einspielen, "upload": senden, "force": senden und den Server
##   überschreiben, "none": nichts.
## Haben beide Seiten seit dem letzten Abgleich gespielt, gewinnt, wer mehr Erfahrung hat;
## der Server behält die überschriebene Fassung.
static func decide(server_gen: int, synced: int, dirty: bool, server_xp: int, local_xp: int) -> String:
	if server_gen > synced:
		if not dirty or server_xp > local_xp:
			return "import"
		return "force"
	if server_gen < synced:
		return "force"
	return "upload" if dirty else "none"


## Dateien aus einer Serverantwort ({suffix: Dateitext}) geprüft:
## {"data": {suffix: Dictionary}, "error": Schlüssel aus MESSAGES oder ""}.
static func decode_files(raw: Variant) -> Dictionary:
	var data := {}
	if not raw is Dictionary:
		return {"data": {}, "error": "damaged"}
	for suffix: Variant in raw:
		var text: Variant = raw[suffix]
		if not suffix is String or suffix not in SaveCoordinator.PROFILE_SUFFIXES or not text is String:
			return {"data": {}, "error": "damaged"}
		var decoded := SaveStore.decode((text as String).to_utf8_buffer())
		match int(decoded["status"]):
			SaveStore.Status.OK:
				data[suffix] = decoded["data"]
			SaveStore.Status.NEWER:
				return {"data": {}, "error": "newer"}
			_:
				return {"data": {}, "error": "damaged"}
	return {"data": data, "error": ""}


## Die Dateien einer Sicherung (Manifest aus `Backups.verify`) zum Senden: {suffix: Dateitext}.
## Ohne settings.cfg und ohne player_id, die der Code ist (SaveArchive.files_for setzt sie
## beim Einspielen neu).
static func encode_generation(generation: Dictionary) -> Dictionary:
	var out := {}
	var dir := str(generation.get("dir", ""))
	var profile := str(generation.get("profile", ""))
	for name: String in generation.get("files", {}):
		var entry: Dictionary = generation["files"][name]
		var suffix := str(entry.get("suffix", ""))
		if bool(entry.get("settings", false)) or suffix not in SaveCoordinator.PROFILE_SUFFIXES \
				or name != Backups.file_name(profile, suffix):
			continue
		var decoded := SaveStore.decode(FileAccess.get_file_as_bytes(dir.path_join(name)))
		if int(decoded["status"]) != SaveStore.Status.OK:
			continue
		var content: Dictionary = (decoded["data"] as Dictionary).duplicate(true)
		if content.has("player_id"):
			content["player_id"] = ""
		out[suffix] = SaveStore.encode(content).get_string_from_utf8()
	return out


## Erfahrung (`total_xp`) aus Dateien wie in `decode_files`; 0 ohne `_level`.
static func xp_of(data: Dictionary) -> int:
	return int((data.get("_level", {}) as Dictionary).get("total_xp", 0))


# --- intern -------------------------------------------------------------------

func _resolve_endpoint() -> String:
	if OS.is_debug_build():
		var override := OS.get_environment("MONSTER_SLAM_SAVE_URL")
		if not override.is_empty():
			return override
	if not OS.has_feature("web"):
		return ""
	var path := str(ProjectSettings.get_setting(PATH_SETTING, DEFAULT_PATH))
	var url: Variant = JavaScriptBridge.eval(
			"new URL(%s, window.location.href).href" % JSON.stringify(path), true)
	return str(url) if url is String else ""


## Das Profil zum Code anlegen (idempotent) und aktiv machen.
func _adopt(code: String) -> String:
	var id := _register(code)
	UserSettings.set_active_profile(id)
	return id


## Trägt das Profil zum Code ein; ein selbst vergebener Name bleibt.
func _register(code: String) -> String:
	var id := SaveCode.profile_id(code)
	if id not in settings.profiles() or settings.own_name(id).is_empty():
		settings.create_profile(SaveCode.pretty(code), id)
	return id


func _reconcile(id: String, server_gen: int, server_data: Dictionary) -> void:
	var local := SaveStore.read(SaveCoordinator.progress_dir.path_join(Backups.file_name(id, "_level")))
	var local_xp := xp_of({"_level": local["data"]}) if int(local["status"]) == SaveStore.Status.OK else 0
	match decide(server_gen, _synced(id), _dirty(id), xp_of(server_data), local_xp):
		"import":
			_import(id, server_gen, server_data)
		"upload":
			await _upload(id, false)
		"force":
			await _upload(id, true)


func _import(id: String, generation: int, data: Dictionary) -> void:
	if not data.is_empty() and SaveCoordinator.profile == id:
		_importing = true
		var ok := SaveCoordinator.import_files(SaveArchive.files_for(data, id))
		_importing = false
		if not ok:
			push_warning("RemoteSave: Serverstand von '%s' nicht einspielbar" % id)
			return
	_set_state(id, generation, false)


func _on_committed(id: String, _reason: String) -> void:
	if not enabled() or _importing or SaveCode.of_profile(id).is_empty():
		return
	_commits += 1
	_set_state(id, _synced(id), true)
	_schedule(SEND_DELAY)


func _schedule(delay: float) -> void:
	if _timer.is_stopped() or _timer.time_left > delay:
		_timer.start(delay)


## Sendet alle Profile, die seit dem letzten Abgleich gespeichert haben.
func _flush() -> void:
	if _sending:
		_schedule(SEND_DELAY)
		return
	for id: String in _state.get_section_keys("dirty") if _state.has_section("dirty") else []:
		if _dirty(id):
			await _upload(id, false)


func _upload(id: String, force: bool) -> void:
	if _sending:
		_schedule(SEND_DELAY)
		return
	var code := SaveCode.of_profile(id)
	var files := encode_generation(SaveCoordinator.latest_generation(id))
	if code.is_empty() or files.is_empty():
		_set_state(id, _synced(id), false)
		return
	_sending = true
	var seen := _commits
	var body := {"action": "save", "code": code, "base": maxi(_synced(id), 0), "files": files}
	if force:
		body["force"] = true
	var answer := await _call(body)
	_sending = false
	if bool(answer.get("ok", false)):
		_set_state(id, int(answer.get("generation", 0)), _commits != seen)
		return
	match str(answer.get("error", "")):
		"conflict":
			await _resolve_conflict(id)
		"network", "rate_limited", "server_error":
			_schedule(RETRY_DELAY)
		"offline":
			pass
		var other:
			push_warning("RemoteSave: Speichern von '%s' abgelehnt (%s)" % [id, other])


## Woanders wurde weitergespielt, während hier gespielt wurde.
func _resolve_conflict(id: String) -> void:
	var answer := await _call({"action": "load", "code": SaveCode.of_profile(id)})
	var files := decode_files(answer.get("files", {}))
	if not bool(answer.get("ok", false)) or not str(files.get("error", "")).is_empty():
		_schedule(RETRY_DELAY)
		return
	var server_gen := int(answer.get("generation", 0))
	var local := SaveCoordinator.latest_generation(id)
	var local_xp := xp_of(decode_files(encode_generation(local))["data"])
	if xp_of(files["data"]) > local_xp and SaveCoordinator.profile == id:
		push_warning("RemoteSave: '%s' woanders weiter gespielt, Serverstand übernommen" % id)
		_import(id, server_gen, files["data"])
	else:
		_set_state(id, server_gen, true)
		await _upload(id, true)


func _call(body: Dictionary) -> Dictionary:
	if not enabled():
		return {"ok": false, "error": "network"}
	if settings.offline():
		return {"ok": false, "error": "offline"}
	var http := HTTPRequest.new()
	# Ohne Thread wie StatsUploader; im Browser gibt es ohnehin keinen.
	http.use_threads = false
	http.timeout = TIMEOUT_SECONDS
	http.body_size_limit = MAX_RESPONSE_BYTES
	add_child(http)
	var packed := JSON.stringify(body).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	var err := http.request_raw(endpoint, ["Content-Type: application/json"], HTTPClient.METHOD_POST, packed)
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": "network"}
	var result: Array = await http.request_completed
	http.queue_free()
	if int(result[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "network"}
	var parsed: Variant = JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())
	if not parsed is Dictionary:
		return {"ok": false, "error": "server_error"}
	return parsed


func _fail(answer: Dictionary) -> Dictionary:
	var key := str(answer.get("error", "server_error"))
	var text := str(MESSAGES.get(key, "Der Server hat einen Fehler gemeldet (%s)." % key))
	return {"ok": false, "error": text}


func _synced(id: String) -> int:
	return int(_state.get_value("synced", id, -1))


func _dirty(id: String) -> bool:
	return bool(_state.get_value("dirty", id, false))


func _set_state(id: String, synced: int, dirty: bool) -> void:
	var changed := _dirty(id) != dirty
	_state.set_value("synced", id, synced)
	_state.set_value("dirty", id, dirty)
	_state.save(state_path)
	if changed:
		pending_changed.emit()
