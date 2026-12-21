class_name ClozeHistory
extends RefCounted
## Wann ein Profil welchen Lückentext zuletzt gesehen hat (ADR 0041, Punkt 3): damit
## `ClozeBoss.choose` über Läufe und Tage hinweg abwechselt. Gespeichert wird je Text nur der
## letzte Zeitpunkt. Ablage: user://progress/<profil>_cloze.json = { "shown": { id: unix } }.

const SAVE_DIR := "user://progress"

var player_id: String
## Text-Id -> Unix-Zeit (s) des letzten Auftritts.
var _shown: Dictionary = {}


func _init(id: String = PlayerProgress.player_id) -> void:
	player_id = id
	_load()


## Text-Id -> Unix-Zeit des letzten Auftritts, für ClozeBoss.choose.
func shown() -> Dictionary:
	return _shown


## Bucht den Auftritt von `cloze_id` (Zeitpunkt `at`, sonst jetzt).
func note_shown(cloze_id: String, at := 0) -> void:
	if cloze_id.is_empty():
		return
	_shown[cloze_id] = at if at > 0 else int(Time.get_unix_time_from_system())
	SaveCoordinator.mark_dirty(self)


func save_path() -> String:
	return "%s/%s_cloze.json" % [SAVE_DIR, player_id]


func save_suffix() -> String:
	return "_cloze"


func save_payload() -> Dictionary:
	return {"shown": _shown.duplicate()}


## Lädt neu (verworfene Welle): ein Text dieser Welle gilt wieder als nicht gezeigt.
func reload() -> void:
	_shown = {}
	_load()


func _load() -> void:
	var read := SaveStore.read(save_path())
	if int(read["status"]) != SaveStore.Status.OK:
		return
	var shown: Variant = (read["data"] as Dictionary).get("shown", {})
	if shown is Dictionary:
		for id in shown:
			_shown[str(id)] = int(shown[id])
