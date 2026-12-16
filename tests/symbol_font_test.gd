extends GdUnitTestSuite
## Jedes Zeichen in UI-Texten steht in einer Schrift des Projekts (ADR 0037). Was fehlt, zeigt
## der Desktop über eine Systemschrift, der Browser aber als leeres Kästchen.

const THEME_PATH := "res://scenes/ui/ui_theme.tres"
const ROOTS := ["res://src", "res://scenes", "res://data/skills", "res://data/spells"]
## Werkbänke sieht der Spieler nicht.
const SKIPPED_DIRS := ["dev"]
## Konsolenausgaben brauchen keine Schrift.
const CONSOLE := ["print(", "print_verbose(", "printerr(", "push_warning(", "push_error("]


func test_every_theme_font_has_every_ui_character() -> void:
	var seen := {}
	for dir: String in ROOTS:
		_scan(dir, seen)
	assert_bool(seen.has(0x1F3F9)).override_failure_message("Der Test findet keine Symbole mehr").is_true()
	var missing: Array[String] = []
	var fonts := _theme_fonts()
	for code: int in seen:
		for where: String in fonts:
			if not (fonts[where] as Font).has_char(code):
				missing.append("%s U+%04X in %s, fehlt in %s" % [char(code), code, seen[code], where])
				break
	assert_array(missing).override_failure_message(
			"Zeichen ohne Grafik, in tools/fonts/build_symbols.py ergänzen:\n  "
			+ "\n  ".join(missing)).is_empty()


## Ein Symbol im Text macht die Zeile nicht höher.
func test_symbols_keep_the_line_height() -> void:
	var font := (load(THEME_PATH) as Theme).default_font
	for size: int in [15, 18, 28]:
		var plain := font.get_string_size("Hg", HORIZONTAL_ALIGNMENT_LEFT, -1, size).y
		var mixed := font.get_string_size("Hg ❤ ✓", HORIZONTAL_ALIGNMENT_LEFT, -1, size).y
		assert_float(mixed).is_equal(plain)


func test_string_parts_skip_comments() -> void:
	assert_str(_strings_of("a = \"x # y\" + 'ü' # ❤")).is_equal("x # yü")
	assert_str(_strings_of("\tprint(\"❤\")")).is_empty()


func _theme_fonts() -> Dictionary:
	var theme := load(THEME_PATH) as Theme
	var fonts := {"default_font": theme.default_font}
	for type in theme.get_font_type_list():
		for font_name in theme.get_font_list(type):
			fonts["%s/%s" % [type, font_name]] = theme.get_font(font_name, type)
	return fonts


## Sammelt Zeichen jenseits von Latin-1 mit ihrer ersten Fundstelle.
func _scan(dir: String, seen: Dictionary) -> void:
	for sub in DirAccess.get_directories_at(dir):
		if sub not in SKIPPED_DIRS:
			_scan(dir.path_join(sub), seen)
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() not in ["gd", "tscn", "json"]:
			continue
		var number := 0
		for line in FileAccess.get_file_as_string(dir.path_join(file)).split("\n"):
			number += 1
			var text := _strings_of(line) if file.ends_with(".gd") else line
			for i in text.length():
				var code := text.unicode_at(i)
				if code > 0xFF and not seen.has(code):
					seen[code] = "%s:%d" % [file, number]


## Die Zeichenketten einer Codezeile, ohne Kommentar und Konsolenausgaben.
func _strings_of(line: String) -> String:
	for call: String in CONSOLE:
		if line.strip_edges().begins_with(call):
			return ""
	var out := ""
	var quote := ""
	var i := 0
	while i < line.length():
		var c := line[i]
		if quote.is_empty():
			if c == "#":
				break
			if c == "\"" or c == "'":
				quote = c
		elif c == "\\":
			i += 1
		elif c == quote:
			quote = ""
		else:
			out += c
		i += 1
	return out
