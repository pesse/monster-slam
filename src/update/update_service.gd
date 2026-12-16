extends Node
## Autoload `UpdateService`: der App-Kanal (ADR 0001) — prüfen, laden, verifizieren,
## ersetzen. Jeder Netzfehler ist ein Zustand, kein Abbruch; die Startprüfung bleibt still.

## Zustand hat sich geändert. Empfänger lesen `state`, `version`, `notes`, `progress`, `error`.
signal changed

enum State {
	IDLE,          ## Nichts anzubieten (oder noch nicht geprüft)
	CHECKING,      ## Manifest wird geholt
	AVAILABLE,     ## Neuere Fassung steht bereit
	DOWNLOADING,   ## EXE wird geladen
	VERIFYING,     ## Prüfsumme und Signatur werden geprüft
	READY,         ## Geprüft und bereit, installiert zu werden
	INSTALLING,    ## Dateien werden getauscht, Neustart folgt
	ERROR,         ## Benannter Fehlschlag; `error` trägt den Text
}

const MANIFEST_URL := "https://github.com/pesse/monster-slam/releases/latest/download/latest.json"

## Schlüssel der Plattform-Blöcke in latest.json.
const PLATFORM_WINDOWS := "windows-x86_64"
const PLATFORM_MACOS := "macos-universal"
const PLATFORM_LINUX := "linux-x86_64"

## Rechte der ersetzten Programmdatei unter Linux: rwxr-xr-x.
const EXECUTABLE_MODE := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER \
		| FileAccess.UNIX_EXECUTE_OWNER | FileAccess.UNIX_READ_GROUP \
		| FileAccess.UNIX_EXECUTE_GROUP | FileAccess.UNIX_READ_OTHER \
		| FileAccess.UNIX_EXECUTE_OTHER

const DOWNLOAD_DIR := "user://updates"

## Größenschranke des Manifests in Bytes, gegen falsch geroutete Ziele.
const MAX_MANIFEST_BYTES := 256 * 1024

var state: State = State.IDLE
var version := ""
var notes := ""
## Download-Fortschritt 0..1, oder -1 solange die Gesamtgröße unbekannt ist.
var progress := -1.0
var error := ""
## Gesetzt ab State.READY: die geprüfte, noch nicht installierte Fassung.
var ready_path := ""

var _http: HTTPRequest
## Der Plattform-Block des Manifests: url, sha256, signature.
var _entry: Dictionary = {}
## Vom Klick ausgelöst: nur dann werden Fehler in der Oberfläche benannt.
var _loud := false


func _ready() -> void:
	_http = HTTPRequest.new()
	# Ohne Thread (CONVENTIONS, Fallen); ein Stillstand endet über HttpWait als Fehler.
	_http.use_threads = false
	_http.download_chunk_size = 1 << 20   # 1 MiB je Frame
	_http.process_mode = Node.PROCESS_MODE_ALWAYS   # HttpWait zählt auch in der Pause
	add_child(_http)
	_cleanup_leftovers()
	_cleanup_old_executable()
	check()


func _process(_delta: float) -> void:
	if state != State.DOWNLOADING:
		return
	var total := _http.get_body_size()
	var got := _http.get_downloaded_bytes()
	var next := (float(got) / float(total)) if total > 0 else -1.0
	if not is_equal_approx(next, progress):
		progress = next
		changed.emit()


## Holt das Manifest und vergleicht es mit der laufenden Fassung. `loud` = Klick. Im Editor
## nur mit `loud`: dort steht die Version des letzten Releases, also immer ein Update.
func check(loud := false) -> void:
	if state in [State.CHECKING, State.DOWNLOADING, State.VERIFYING, State.INSTALLING]:
		return
	if not loud and OS.has_feature("editor"):
		return
	# Im Browser liefert der Server die neue Fassung aus.
	if OS.has_feature("web"):
		return
	_loud = loud
	_set_state(State.CHECKING)
	var err := _http.request(MANIFEST_URL)
	if err != OK:
		_fail("Update-Prüfung nicht möglich (Fehler %d)." % err)
		return
	_on_manifest.callv(await HttpWait.completed(_http))


func _on_manifest(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_TIMEOUT:
		_fail("Update-Server antwortet nicht.")
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Update-Server nicht erreichbar.")
		return
	if code != 200:
		_fail("Update-Server antwortet mit HTTP %d." % code)
		return
	if body.size() > MAX_MANIFEST_BYTES:
		_fail("Update-Manifest unplausibel groß — verworfen.")
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary:
		_fail("Update-Manifest unlesbar.")
		return

	var manifest: Dictionary = parsed
	var platforms: Dictionary = manifest.get("platforms", {})
	if not platforms.has(platform()):
		_set_state(State.IDLE)
		return
	var entry: Dictionary = platforms[platform()]
	for field in ["url", "sha256", "signature"]:
		if str(entry.get(field, "")).is_empty():
			_fail("Update-Manifest unvollständig (%s fehlt)." % field)
			return

	var offered := str(manifest.get("version", ""))
	if not SemVer.is_newer(offered, SemVer.app_version()):
		_set_state(State.IDLE)
		return

	version = offered
	notes = ReleaseNotes.compose(manifest, SemVer.app_version())
	_entry = entry
	_set_state(State.AVAILABLE)


## Der Plattform-Block in latest.json für diesen Build, "" ohne Releases.
static func platform() -> String:
	if OS.has_feature("windows"):
		return PLATFORM_WINDOWS
	if OS.has_feature("macos"):
		return PLATFORM_MACOS
	if OS.has_feature("linuxbsd") and OS.has_feature("x86_64"):
		return PLATFORM_LINUX
	return ""


## Ob das Spiel sich selbst ersetzen kann: unter Windows und Linux. Im signierten
## macOS-Bundle bräche eine getauschte Programmdatei die Signatur (ADR 0015).
static func can_self_install() -> bool:
	return OS.has_feature("windows") or platform() == PLATFORM_LINUX


## Öffnet die angebotene Fassung im Browser — der Weg auf Plattformen ohne Selbstersetzen.
func open_download() -> void:
	if state != State.AVAILABLE:
		return
	OS.shell_open(str(_entry["url"]))


## Lädt die angebotene Fassung und prüft sie. Endet in READY (installierbar) oder ERROR.
func download() -> void:
	if state != State.AVAILABLE or not can_self_install():
		return
	_loud = true
	if DirAccess.make_dir_recursive_absolute(DOWNLOAD_DIR) != OK:
		_fail("Download-Verzeichnis nicht anlegbar.")
		return
	var suffix := ".exe" if OS.has_feature("windows") else ".x86_64"
	var target := "%s/MonsterSlam-%s%s" % [DOWNLOAD_DIR, version, suffix]
	progress = -1.0
	_set_state(State.DOWNLOADING)
	_http.download_file = target
	var err := _http.request(str(_entry["url"]))
	if err != OK:
		_http.download_file = ""
		_fail("Download nicht startbar (Fehler %d)." % err)
		return
	_on_download.callv(await HttpWait.completed(_http) + [target])


func _on_download(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray, target: String) -> void:
	_http.download_file = ""
	if result == HTTPRequest.RESULT_TIMEOUT:
		_discard(target)
		_fail("Download hängt: Es kommt nichts mehr an. Später noch einmal versuchen.")
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_discard(target)
		_fail("Download fehlgeschlagen (HTTP %d)." % code)
		return

	progress = 1.0
	_set_state(State.VERIFYING)
	# Einen Frame durchlassen, damit „Wird geprüft“ sichtbar wird.
	await get_tree().process_frame

	var problem := ReleaseVerifier.problem(
		target, str(_entry.get("sha256", "")), str(_entry.get("signature", ""))
	)
	if not problem.is_empty():
		# Eine Datei, die die Prüfung nicht besteht, bleibt nicht liegen.
		_discard(target)
		_fail(problem)
		return

	ready_path = target
	_set_state(State.READY)


## Ersetzt die laufende Programmdatei durch die geprüfte Fassung und startet neu. Erst
## umbenennen (unter Windows und Linux auch laufend erlaubt), dann schreiben, sonst
## zurückrollen.
func install() -> void:
	if state != State.READY or not can_self_install():
		return
	_loud = true
	_set_state(State.INSTALLING)
	var problem := _swap()
	if problem.is_empty():
		return
	_fail(problem)


## "" bei Erfolg (danach läuft der Prozess nur noch bis zum quit()), sonst der Grund.
func _swap() -> String:
	if OS.has_feature("editor"):
		# Im Editor wäre die „Programmdatei" die Godot-Binärdatei.
		return "Im Editor wird nichts ersetzt — Update nur im gebauten Spiel."
	var current := OS.get_executable_path()
	var backup := current + ".old"
	var fresh := ProjectSettings.globalize_path(ready_path)
	if not FileAccess.file_exists(fresh):
		return "Die geladene Fassung ist nicht mehr da."

	# Ein Rest aus einem früheren, unvollständigen Versuch würde das Umbenennen blockieren.
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)

	if DirAccess.rename_absolute(current, backup) != OK:
		return "Programmdatei ist gesperrt. Neue Fassung liegt hier: %s" % fresh

	var moved := DirAccess.rename_absolute(fresh, current)
	if moved != OK:
		# Über Laufwerksgrenzen hinweg kann nicht umbenannt werden — dann kopieren.
		moved = DirAccess.copy_absolute(fresh, current)
	if moved != OK:
		DirAccess.rename_absolute(backup, current)
		return "Ersetzen fehlgeschlagen, alter Stand wiederhergestellt. Neue Fassung: %s" % fresh
	# Download und Kopie kommen ohne Ausführungsrecht an.
	if not OS.has_feature("windows"):
		FileAccess.set_unix_permissions(current, EXECUTABLE_MODE)

	if OS.create_process(current, []) == -1:
		# Ersetzt ist ersetzt; ein Rückroll wäre hier schlimmer als ein Handstart.
		return "Ersetzt, aber Neustart fehlgeschlagen. Bitte das Spiel neu starten."
	get_tree().quit()
	return ""


## Löscht die verdrängte Programmdatei des vorigen Starts (bis zum Prozessende gesperrt).
func _cleanup_old_executable() -> void:
	if OS.has_feature("editor") or not can_self_install():
		return
	var backup := OS.get_executable_path() + ".old"
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)


## Leert das Download-Verzeichnis; beim Start läuft dort nichts.
func _cleanup_leftovers() -> void:
	var dir := DirAccess.open(DOWNLOAD_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)


func _discard(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _set_state(next: State) -> void:
	state = next
	if next != State.ERROR:
		error = ""
	changed.emit()


func _fail(message: String) -> void:
	if _loud:
		push_warning("UpdateService: %s" % message)
		error = message
		state = State.ERROR
		changed.emit()
	else:
		# Startprüfung: nichts anzeigen, nur vermerken.
		print("UpdateService: %s" % message)
		_set_state(State.IDLE)
