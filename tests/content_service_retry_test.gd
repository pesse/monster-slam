extends GdUnitTestSuite
## Ein Pack, dessen Prüfsumme nicht zum Verzeichnis passt, wird einmal mit frisch geholtem
## Verzeichnis neu geladen — beim Veröffentlichen kommen Packs und Verzeichnis nacheinander.
## Ohne Netz: `_fetch` liefert vorbereitete Antworten.

const PACK_ID := "zz-retry"
const PAYLOAD := "kein zip, nur Bytes"


class FakeService extends "res://src/content/content_service.gd":
	var indexes: Array = []   # nacheinander gelieferte Verzeichnisse
	var index_calls := 0
	var downloads := 0

	func _fetch(url: String, _headers := PackedStringArray(), download_to := "") -> Dictionary:
		if url.ends_with("/index.json"):
			var body: String = JSON.stringify(indexes[mini(index_calls, indexes.size() - 1)])
			index_calls += 1
			return {"error": "", "body": body.to_utf8_buffer()}
		downloads += 1
		var file := FileAccess.open(download_to, FileAccess.WRITE)
		file.store_string(PAYLOAD)
		file.close()
		return {"error": "", "body": PackedByteArray()}


func after_test() -> void:
	DirAccess.remove_absolute("user://tmp/%s.download" % PACK_ID)


func _index(sha: String) -> Dictionary:
	return {"schemaVersion": 1, "packs": [{"id": PACK_ID, "license": "own", "protected": false,
			"version": sha.left(12), "minVersion": "0.1.0", "file": PACK_ID + ".zip",
			"size": PAYLOAD.length(), "sha256": sha}]}


func _service(indexes: Array) -> FakeService:
	var service: FakeService = auto_free(FakeService.new())
	service.indexes = indexes
	add_child(service)
	return service


func _install(service: FakeService) -> PackInstaller.Summary:
	assert_str(await service._load_index()).is_empty()
	service.rebuild()
	return await service._install_one(service.find(PACK_ID), false)


func test_a_stale_index_is_fetched_again() -> void:
	var real := PAYLOAD.sha256_text()
	var service := _service([_index("0".repeat(64)), _index(real)])
	var summary := await _install(service)
	# Die Prüfsumme passt jetzt; dass die Bytes kein ZIP sind, meldet erst der Installer.
	assert_str(summary.error).is_equal("Pack ist kein gültiges ZIP.")
	assert_int(service.index_calls).is_equal(2)
	assert_int(service.downloads).is_equal(2)


func test_a_second_mismatch_gives_up() -> void:
	var service := _service([_index("0".repeat(64))])
	var summary := await _install(service)
	assert_str(summary.error).starts_with("Prüfsumme weicht ab")
	assert_int(service.index_calls).is_equal(2)
	assert_int(service.downloads).is_equal(2)
