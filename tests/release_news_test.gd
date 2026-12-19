extends GdUnitTestSuite
## Neuigkeiten-Dialog: Einträge aus docs/news.json, was neu ist, Aufbau des Dialogs.

const FIXTURE := "res://tests/fixtures/news/news.json"


func test_liest_nur_eintraege_mit_version() -> void:
	var entries := ReleaseNews.load_entries(FIXTURE)
	assert_int(entries.size()).is_equal(2)
	assert_str(str(entries[0]["version"])).is_equal("0.56.0")


func test_ohne_datei_keine_eintraege() -> void:
	assert_array(ReleaseNews.load_entries("res://tests/fixtures/news/fehlt.json")).is_empty()


func test_neu_ist_was_nach_der_gesehenen_fassung_kam() -> void:
	var entries := ReleaseNews.load_entries(FIXTURE)
	assert_bool(ReleaseNews.is_new(entries[0], "0.55.0")).is_true()
	assert_bool(ReleaseNews.is_new(entries[1], "0.55.0")).is_false()
	assert_bool(ReleaseNews.has_unseen(entries, "0.55.0")).is_true()
	assert_bool(ReleaseNews.has_unseen(entries, "0.56.0")).is_false()


func test_ohne_gesehene_fassung_ist_nichts_neu() -> void:
	assert_bool(ReleaseNews.has_unseen(ReleaseNews.load_entries(FIXTURE), "")).is_false()


func test_gesehen_wird_die_neuere_aus_app_und_eintraegen() -> void:
	var entries := ReleaseNews.load_entries(FIXTURE)
	assert_str(ReleaseNews.seen_after(entries, "0.55.0")).is_equal("0.56.0")
	assert_str(ReleaseNews.seen_after(entries, "0.57.0")).is_equal("0.57.0")
	assert_str(ReleaseNews.seen_after([] as Array[Dictionary], "0.55.0")).is_equal("0.55.0")


func test_datum() -> void:
	assert_str(ReleaseNews.date_label("2026-12-08T10:00:00Z")).is_equal("08.12.2026")
	assert_str(ReleaseNews.date_label("")).is_empty()


func test_markierung_verschwindet_im_text() -> void:
	assert_str(MarkdownToBbcode.convert("**A** <!-- web -->\nText")).is_equal("[b]A[/b] \nText")


func test_dialog_baut_je_fassung_einen_abschnitt_und_markiert_neue() -> void:
	var dialog: NewsDialog = auto_free(load("res://scenes/ui/news_dialog.tscn").instantiate())
	add_child(dialog)
	dialog.open(ReleaseNews.load_entries(FIXTURE), "0.55.0")
	var entries := dialog.get_node("%Entries")
	var sections := entries.get_children().filter(func(n): return n.name != "Empty")
	assert_int(sections.size()).is_equal(2)
	assert_bool((sections[0].get_node("%NewMark") as Label).visible).is_true()
	assert_bool((sections[1].get_node("%NewMark") as Label).visible).is_false()
	assert_str((sections[0].get_node("%Version") as Label).text).is_equal("Version 0.56.0")
	assert_bool((dialog.get_node("%Empty") as Label).visible).is_false()


func test_dialog_ohne_eintraege_sagt_das() -> void:
	var dialog: NewsDialog = auto_free(load("res://scenes/ui/news_dialog.tscn").instantiate())
	add_child(dialog)
	dialog.open([] as Array[Dictionary], "")
	assert_bool((dialog.get_node("%Empty") as Label).visible).is_true()
