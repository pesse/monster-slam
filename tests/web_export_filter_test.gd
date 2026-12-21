extends GdUnitTestSuite
## Die Browser-Fassung (Preset „Web ISTQB“) trägt aus `data/language/` nur ISTQB: jede andere
## Datei einer Kategorie, die dort ISTQB und Bücher mischt, steht im Ausschlussfilter.

const PRESETS := "res://export_presets.cfg"
const WEB_PRESET := "Web ISTQB"
## Ordner mit ISTQB- und Buchdateien nebeneinander, und das Präfix der ISTQB-Dateien.
const MIXED_DIRS := ["data/language/terms", "data/language/cloze"]
const ISTQB_PREFIX := "de_istqb_"


func _web_excludes() -> PackedStringArray:
	var config := ConfigFile.new()
	assert_int(config.load(PRESETS)).is_equal(OK)
	for section in config.get_sections():
		if not section.ends_with(".options") \
				and str(config.get_value(section, "name", "")) == WEB_PRESET:
			var out := PackedStringArray()
			for pattern in str(config.get_value(section, "exclude_filter", "")).split(","):
				out.append(pattern.strip_edges())
			return out
	return PackedStringArray()


func test_the_web_preset_leaves_out_every_book_file_beside_istqb() -> void:
	var excludes := _web_excludes()
	assert_array(excludes).is_not_empty()
	for dir in MIXED_DIRS:
		for file in DirAccess.get_files_at("res://" + dir):
			if file.begins_with(ISTQB_PREFIX) or not file.ends_with(".json"):
				continue
			var path := "%s/%s" % [dir, file]
			assert_bool(Array(excludes).any(func(pattern: String) -> bool:
				return path.match(pattern))).override_failure_message(path).is_true()
