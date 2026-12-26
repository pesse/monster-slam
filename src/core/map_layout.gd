class_name MapLayout
extends RefCounted
## Bilder und Punkte der Karten eines Buchs (ADR 0006, 0031): `book.webp`, `unit<n>.webp`,
## Masken `unit<n>_<mask>.webp` und `map.json` (Punkte in Anteilen 0..1, gesetzt in
## scenes/dev/map_lab.tscn). Gelesen aus dem Karten-Pack des Buchs, sonst aus
## assets/maps/<book>/ (nur im Editor-Lauf, der Export trägt keine Karten).
## Aufbau von `map.json`:
##
##     { "units": { "2": {"x": 0.41, "y": 0.62}, …, "path": [{x, y}, …], "path/2": […] },
##       "areas": { "2": { "t1": {x, y}, …, "all": {x, y}, "boss": {x, y}, "path": […] } },
##       (ein Weg je Ast: `path`, `path/2`, `path/3` …; ältere Clients kennen nur `path`)
##       "themes": { "2": "desert", "3": { "default": "outback", "t3": "homestead" } },
##       "cutscenes": { "2": {"scene": "plan", "title": "…"} },   (Belohnung für die ganz gemeisterte Unit, UnitCutscene)
##       "ambience": { "2": [ {"kind": "water", "style": "rings"}, {"kind": "mist", "mask": "mist2"},
##                            {"kind": "smoke", "x": …, "y": …, "size": 1.0, "intensity": 1.5} ] } }
##
## Zu `ambience` siehe docs/ARCHITECTURE.md „Karte und Laufanfrage“.

## Die Quelle der Karten im Repo; aus ihr baut der Karten-Pack.
const ROOT := "res://assets/maps"
## Schlüssel des ersten Wegs; weitere Äste heißen `path/2`, `path/3` …
const PATH_KEY := "path"
## WebP zuerst: die PNGs daneben sind die Quellen und gehen in keinen Pack.
const EXTENSIONS := ["webp", "png", "jpg"]
## Bewegte Flächen der Gebietskarte, je eine Maske. Die Maske von "birds" bleibt unsichtbar:
## dort fliegen auf einen Klick Vögel auf (MapBirds), die Intensität ist die Größe des Schwarms.
const AREA_KINDS := ["water", "falls", "mist", "birds", "drift"]
## Bewegte Quellen, je ein Punkt.
const SPOT_KINDS := ["smoke", "ember", "torch", "volcano", "dust_devil"]
## Wetter über der ganzen Karte, ohne Maske und Punkt; je Art gilt der erste Eintrag.
const SKY_KINDS := ["clouds", "gust"]
## Formen je Art, die erste ist die ohne Angabe.
const STYLES := {"water": ["field", "rings"]}
## Höchste Intensität eines Effekts (1 ist normal).
const INTENSITY_MAX := 2.0
## Weitere Einstellungen je Flächen- und Wetter-Art: `key` ist das Uniform des Shaders, `default` sein
## Wert dort, `style` beschränkt den Regler auf eine Form. Die Werkbank baut daraus ihre Regler.
const PARAMS := {
	"water": [
		{"key": "wave_size", "label": "Wellengröße", "min": 0.4, "max": 3.0, "step": 0.05, "default": 1.0},
		{"key": "speed", "label": "Tempo", "min": 0.0, "max": 3.0, "step": 0.05, "default": 1.0},
		{"key": "direction", "label": "Richtung (°)", "min": -180.0, "max": 180.0, "step": 5.0, "default": 0.0},
		{"key": "glint", "label": "Glanz", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.3},
		{"key": "ring_rate", "label": "Ringe je Sekunde", "min": 0.05, "max": 1.5, "step": 0.05,
				"default": 0.35, "style": "rings"},
		{"key": "ring_size", "label": "Ringgröße", "min": 0.4, "max": 3.0, "step": 0.05,
				"default": 1.0, "style": "rings"},
	],
	"falls": [
		{"key": "speed", "label": "Tempo", "min": 0.0, "max": 3.0, "step": 0.05, "default": 1.0},
		{"key": "foam", "label": "Gischt", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.5},
	],
	"mist": [
		{"key": "density", "label": "Dichte der Schwaden", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.85},
		{"key": "haze", "label": "Schleier", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.22},
		{"key": "puff_size", "label": "Schwadengröße", "min": 0.3, "max": 3.0, "step": 0.05, "default": 1.0},
		{"key": "speed", "label": "Zug", "min": 0.0, "max": 4.0, "step": 0.05, "default": 1.0},
		{"key": "direction", "label": "Richtung (°)", "min": -180.0, "max": 180.0, "step": 5.0, "default": 14.0},
	],
	"drift": [
		{"key": "density", "label": "Dichte der Fahnen", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.6},
		{"key": "streak", "label": "Fahnenlänge", "min": 0.3, "max": 3.0, "step": 0.05, "default": 1.0},
		{"key": "speed", "label": "Tempo", "min": 0.0, "max": 3.0, "step": 0.05, "default": 1.0},
		{"key": "direction", "label": "Richtung (°)", "min": -180.0, "max": 180.0, "step": 5.0, "default": 0.0},
	],
	"clouds": [
		{"key": "cover", "label": "Bedeckung", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.5},
		{"key": "darkness", "label": "Schattentiefe", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.45},
		{"key": "cloud_size", "label": "Wolkengröße", "min": 0.3, "max": 3.0, "step": 0.05, "default": 1.0},
		{"key": "speed", "label": "Zug", "min": 0.0, "max": 4.0, "step": 0.05, "default": 1.0},
		{"key": "direction", "label": "Richtung (°)", "min": -180.0, "max": 180.0, "step": 5.0, "default": 20.0},
	],
	"gust": [
		{"key": "every", "label": "Alle … s", "min": 8.0, "max": 240.0, "step": 1.0, "default": 70.0},
		{"key": "span", "label": "Dauer (s)", "min": 3.0, "max": 15.0, "step": 0.5, "default": 7.0},
		{"key": "density", "label": "Dichte", "min": 0.0, "max": 1.0, "step": 0.05, "default": 0.6},
		{"key": "direction", "label": "Richtung (°)", "min": -180.0, "max": 180.0, "step": 5.0, "default": 0.0},
	],
}
## Breite einer Maske (px); die Höhe folgt dem Seitenverhältnis des Bildes.
const MASK_WIDTH := 1024

## Nur aus ROOT lesen, nie aus einem Pack: für die Werkbänke, die dorthin schreiben.
static var bundled_only := false

## Geladene Bilder, über den Szenenwechsel hinaus gehalten: Godots Ressourcen-Cache vergisst
## ein Bild, sobald niemand es mehr hält.
static var _cache := {}
## Pfade, die im Hintergrund laden: res:// -> true (ResourceLoader.load_threaded_request),
## user:// -> Task-Id im WorkerThreadPool.
static var _pending := {}
## Ergebnisse der Hintergrund-Tasks für user://, Pfad -> Image.
static var _loaded_images := {}
static var _images_lock := Mutex.new()
## ContentRegistry.generation beim letzten Zugriff; ändert sie sich, gilt der Cache nicht mehr.
static var _generation := -1


## Der Ordner im Repo; Werkbänke und Tests schreiben und listen dort.
static func dir_of(book: String) -> String:
	return "%s/%s" % [ROOT, book]


## Der Ordner, aus dem das Spiel liest: der Karten-Pack des Buchs, sonst `dir_of`.
static func source_of(book: String) -> String:
	if not bundled_only:
		var installed := ContentRegistry.asset_dir(ContentRegistry.MAPS, book)
		if not installed.is_empty():
			return installed
	return dir_of(book)


## Das map.json im Repo (`dir_of`).
static func json_path(book: String) -> String:
	return "%s/map.json" % dir_of(book)


static func data(book: String) -> Dictionary:
	var text := FileAccess.get_file_as_string("%s/map.json" % source_of(book))
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


## Schreibt map.json — nur aus der Werkbank im Editor-Lauf, im Export ist res:// read-only.
static func save(book: String, content: Dictionary) -> Error:
	DirAccess.make_dir_recursive_absolute(dir_of(book))
	var file := FileAccess.open(json_path(book), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(content, "\t", false) + "\n")
	file.close()
	return OK


## Das Bild `name` (ohne Endung) eines Buchs, oder null.
static func texture(book: String, name: String) -> Texture2D:
	_check_generation()
	var path := texture_path(book, name)
	if path.is_empty():
		return null
	if not _cache.has(path):
		_cache[path] = _imported(path) if path.begins_with("res://") else _unimported(path)
	return _cache[path]


## Ein importiertes Bild aus res://. Läuft es schon im Hintergrund, wartet
## `load_threaded_get` nur den Rest ab.
static func _imported(path: String) -> Texture2D:
	var loaded: Resource = ResourceLoader.load_threaded_get(path) if _pending.has(path) else load(path)
	_pending.erase(path)
	return loaded as Texture2D


## Ein Bild aus einem Pack: ohne Import, die Textur entsteht hier im Hauptthread.
static func _unimported(path: String) -> Texture2D:
	var image: Image = null
	if _pending.has(path):
		WorkerThreadPool.wait_for_task_completion(int(_pending[path]))
		_pending.erase(path)
		_images_lock.lock()
		image = _loaded_images.get(path)
		_loaded_images.erase(path)
		_images_lock.unlock()
	else:
		image = _read_image(path)
	return ImageTexture.create_from_image(image) if image != null else null


static func _read_image(path: String) -> Image:
	var image := Image.load_from_file(path)
	return image if image != null and not image.is_empty() else null


static func _load_in_background(path: String) -> void:
	var image := _read_image(path)
	_images_lock.lock()
	_loaded_images[path] = image
	_images_lock.unlock()


## Der Pfad des Bildes `name`, oder "" ohne Bild.
static func texture_path(book: String, name: String) -> String:
	var dir := source_of(book)
	var imported := dir.begins_with("res://")
	for ext in EXTENSIONS:
		var path := "%s/%s.%s" % [dir, name, ext]
		if ResourceLoader.exists(path) if imported else FileAccess.file_exists(path):
			return path
	return ""


## Stößt das Laden der Gebietskarten im Hintergrund an; `texture` holt sie später ab.
static func preload_unit_textures(book: String, units: Array) -> void:
	_check_generation()
	for unit in units:
		var path := texture_path(book, "unit%d" % int(unit))
		if path.is_empty() or _cache.has(path) or _pending.has(path):
			continue
		if not path.begins_with("res://"):
			_pending[path] = WorkerThreadPool.add_task(_load_in_background.bind(path))
		elif ResourceLoader.load_threaded_request(path) == OK:
			_pending[path] = true


## Nach einer Pack-Installation können dieselben Pfade neue Bilder tragen.
static func _check_generation() -> void:
	if _generation == ContentRegistry.generation:
		return
	_generation = ContentRegistry.generation
	for path in _pending:
		if not str(path).begins_with("res://"):
			WorkerThreadPool.wait_for_task_completion(int(_pending[path]))
		else:
			ResourceLoader.load_threaded_get(str(path))
	_pending.clear()
	_loaded_images.clear()
	_cache.clear()


static func book_texture(book: String) -> Texture2D:
	return texture(book, "book")


static func unit_texture(book: String, unit: int) -> Texture2D:
	return texture(book, "unit%d" % unit)


## {x, y} -> Vector2, oder Vector2.INF, wenn es kein Punkt ist.
static func point(value: Variant) -> Vector2:
	if not value is Dictionary or not (value as Dictionary).has("x") or not (value as Dictionary).has("y"):
		return Vector2.INF
	return Vector2(float(value["x"]), float(value["y"]))


static func to_json_point(at: Vector2) -> Dictionary:
	return {"x": snappedf(at.x, 0.001), "y": snappedf(at.y, 0.001)}


## Die Punkte der Units auf der Buchkarte: "<unit>" -> Vector2.
static func unit_points(content: Dictionary) -> Dictionary:
	return _points_of(_units(content))


## Die Wege der Buchkarte, je Ast eine Liste von Punkten, oder [] — dann verbindet ein Weg
## die Units der Reihe nach.
static func book_paths(content: Dictionary) -> Array:
	return _paths_of(_units(content))


## Die Punkte der Level einer Unit: "t1" … "boss" -> Vector2.
static func area_points(content: Dictionary, unit: int) -> Dictionary:
	return _points_of(_area(content, unit))


## Die höchste Teilnummer, für die die Gebietskarte einen Punkt hat („t6“ -> 6), 0 ohne.
static func area_parts(content: Dictionary, unit: int) -> int:
	var highest := 0
	for key in _points_of(_area(content, unit)):
		var name := str(key)
		if name.begins_with("t") and name.substr(1).is_valid_int():
			highest = maxi(highest, int(name.substr(1)))
	return highest


## Die Wege der Gebietskarte wie `book_paths`; ohne verbindet ein Weg die Level direkt.
static func area_paths(content: Dictionary, unit: int) -> Array:
	return _paths_of(_area(content, unit))


## Ist `key` ein Weg (`path`, `path/2` …) und kein Ort?
static func is_path_key(key: String) -> bool:
	return key == PATH_KEY or (key.begins_with(PATH_KEY + "/") and key.substr(PATH_KEY.length() + 1).is_valid_int())


## Die Wege eines Abschnitts als Schlüssel, `path` zuerst, dann nach Nummer.
static func path_keys(section: Dictionary) -> Array:
	var keys: Array = section.keys().map(func(k): return str(k)).filter(is_path_key)
	keys.sort_custom(func(a: String, b: String) -> bool: return _branch(a) < _branch(b))
	return keys


static func _branch(key: String) -> int:
	return 1 if key == PATH_KEY else int(key.substr(PATH_KEY.length() + 1))


## Was sich auf der Gebietskarte einer Unit bewegt: { kind, mask, intensity, style } und die
## Werte aus `PARAMS` für eine Fläche, { kind, at: Vector2, size, intensity } für eine Quelle,
## { kind, intensity } und die Werte aus `PARAMS` für Wetter. Was nicht passt, fällt weg; von
## zwei Flächen mit derselben Maske und von zweimal demselben Wetter gilt das erste.
static func ambience(content: Dictionary, unit: int) -> Array:
	var all: Variant = content.get("ambience", {})
	if not all is Dictionary:
		return []
	var raw: Variant = (all as Dictionary).get(str(unit), [])
	var out: Array = []
	if not raw is Array:
		return out
	var taken := {}
	for entry in raw:
		var parsed := ambience_entry(entry)
		if parsed.is_empty():
			continue
		# Masken-Namen tragen kein Leerzeichen, so trifft ein Wetter nie eine Maske.
		var key: Variant = "sky " + str(parsed["kind"]) if parsed["kind"] in SKY_KINDS else parsed.get("mask")
		if key != null:
			if taken.has(key):
				continue
			taken[key] = true
		out.append(parsed)
	return out


## Ein Eintrag aus `ambience`, gelesen; {} wenn er nicht taugt.
static func ambience_entry(entry: Variant) -> Dictionary:
	if not entry is Dictionary:
		return {}
	var kind := str((entry as Dictionary).get("kind", ""))
	var intensity := clampf(float(entry.get("intensity", 1.0)), 0.0, INTENSITY_MAX)
	if kind in AREA_KINDS:
		var styles: Array = STYLES.get(kind, [""])
		var style := str(entry.get("style", styles[0]))
		var mask := str(entry.get("mask", kind))
		if not is_mask_of(mask, kind):
			return {}
		return _with_params({"kind": kind, "mask": mask, "intensity": intensity,
				"style": style if style in styles else styles[0]}, entry)
	if kind in SKY_KINDS:
		return _with_params({"kind": kind, "intensity": intensity}, entry)
	if kind in SPOT_KINDS:
		var at := point(entry)
		if not _inside(at):
			return {}
		return {"kind": kind, "at": at, "size": clampf(float(entry.get("size", 1.0)), 0.2, 4.0),
				"intensity": intensity}
	return {}


## `out` mit den Werten aus `PARAMS` seiner Art, aus `entry` gelesen und begrenzt.
static func _with_params(out: Dictionary, entry: Dictionary) -> Dictionary:
	for param: Dictionary in PARAMS.get(out["kind"], []):
		out[param["key"]] = clampf(float(entry.get(param["key"], param["default"])),
				param["min"], param["max"])
	return out


## Ob `mask` ein Name für eine Maske der Art `kind` ist: die Art selbst oder mit Nummer.
static func is_mask_of(mask: String, kind: String) -> bool:
	return mask == kind or (mask.begins_with(kind) and mask.trim_prefix(kind).is_valid_int()
			and int(mask.trim_prefix(kind)) >= 2)


## Die Datei einer Maske, wie für `texture` (ohne Endung).
static func mask_name(unit: int, mask: String) -> String:
	return "unit%d_%s" % [unit, mask]


## Die Maske im Repo (`dir_of`), für die Werkbank.
static func mask_path(book: String, unit: int, mask: String) -> String:
	return "%s/%s.webp" % [dir_of(book), mask_name(unit, mask)]


## Die Masken der Flächen in `entries` (aus `ambience`): mask -> Texture2D, nur die es gibt.
static func ambience_masks(book: String, unit: int, entries: Array) -> Dictionary:
	var out := {}
	for entry: Dictionary in entries:
		if entry.has("mask"):
			var mask := texture(book, mask_name(unit, entry["mask"]))
			if mask != null:
				out[entry["mask"]] = mask
	return out


static func _inside(at: Vector2) -> bool:
	return at.is_finite() and at.x >= 0.0 and at.y >= 0.0 and at.x <= 1.0 and at.y <= 1.0


## Alle Punkte eines Abschnitts außer dem Weg: key -> Vector2.
static func _points_of(section: Dictionary) -> Dictionary:
	var out := {}
	for key in section:
		if is_path_key(str(key)):
			continue
		var at := point(section[key])
		if at != Vector2.INF:
			out[str(key)] = at
	return out


static func _paths_of(section: Dictionary) -> Array:
	var out: Array = []
	for key in path_keys(section):
		var line: Array = []
		var raw: Variant = section[key]
		if raw is Array:
			for value in raw:
				var at := point(value)
				if at != Vector2.INF:
					line.append(at)
		if line.size() >= 2:
			out.append(line)
	return out


static func _units(content: Dictionary) -> Dictionary:
	var units: Variant = content.get("units", {})
	return units if units is Dictionary else {}


static func _area(content: Dictionary, unit: int) -> Dictionary:
	var areas: Variant = content.get("areas", {})
	if not areas is Dictionary:
		return {}
	var area: Variant = (areas as Dictionary).get(str(unit), {})
	return area if area is Dictionary else {}
