class_name ReleaseNews
extends RefCounted
## Die Neuigkeiten, die mit dem Spiel kommen: `docs/news.json`, geschrieben beim Export von
## `tools/release/news.py`, Format wie `history` in latest.json, neuester zuerst. Fehlt die
## Datei (Entwicklungsstand), gibt es keine Einträge.

const PATH := "res://docs/news.json"


static func load_entries(path := PATH) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		return out
	for entry in data:
		if entry is Dictionary and not str(entry.get("version", "")).is_empty():
			out.append(entry)
	return out


## Ist der Eintrag neuer als die zuletzt gesehene Fassung? Ohne gesehene Fassung ist nichts neu.
static func is_new(entry: Dictionary, seen: String) -> bool:
	return not seen.is_empty() and SemVer.is_newer(str(entry.get("version", "")), seen)


static func has_unseen(entries: Array[Dictionary], seen: String) -> bool:
	return entries.any(func(e: Dictionary) -> bool: return is_new(e, seen))


## Was nach dem Lesen als gesehen gilt: die neuere aus laufender Fassung und neuestem Eintrag.
static func seen_after(entries: Array[Dictionary], app_version: String) -> String:
	var newest := app_version
	for entry in entries:
		var v := str(entry["version"])
		if newest.is_empty() or SemVer.is_newer(v, newest):
			newest = v
	return newest


## „2026-12-18T10:00:00Z“ -> „18.12.2026“; Unlesbares bleibt leer.
static func date_label(iso: String) -> String:
	var parts := iso.left(10).split("-")
	if parts.size() != 3:
		return ""
	return "%s.%s.%s" % [parts[2], parts[1], parts[0]]
