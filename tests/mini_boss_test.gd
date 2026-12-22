extends GdUnitTestSuite
## Der Mini-Boss (ADR 0034): welche Welle, welches Wort, wohin die Splitter fallen.
##
## Mit erfundenen Kandidaten in der Form einer WaveGenerator.listing(), ohne Sprachdaten.


func _translate(source: String, direction := "de_to_fr", help := false) -> Dictionary:
	return {"source": {"id": source}, "learnable_id": "translate:%s:%s" % [direction, source],
		"definition": {"task_type": "translate", "direction": direction}, "help": help}


func _form(source: String, form: String) -> Dictionary:
	return {"source": {"id": source}, "learnable_id": "conj:%s:%s" % [form, source],
		"definition": {"task_type": "conjugation", "requires_form": form}}


func test_every_fifth_wave_ends_with_a_mini_boss() -> void:
	var due: Array = []
	for wave in range(0, 16):
		if MiniBoss.due(wave):
			due.append(wave)
	assert_array(due).is_equal([5, 10, 15])


## Gespeichert wird, was aus ist: eine neue Art ist von selbst dabei (ADR 0043).
func test_chosen_kinds_are_all_but_the_switched_off() -> void:
	assert_array(MiniBoss.kinds_without([])).is_equal(MiniBoss.KINDS)
	assert_array(MiniBoss.kinds_without(["cloze", "unknown"])).is_equal(["forms", "duel"])
	assert_array(MiniBoss.kinds_without(MiniBoss.KINDS)).is_empty()


## Die Buchkarte zeigt nur, was mit den Aufgaben des Buchs auftreten kann (ADR 0043, Punkt 2):
## ohne Formen und Lückentext bleibt das Duell, mit beidem kommen alle drei.
func test_the_kinds_follow_the_tasks_of_the_book() -> void:
	var plain: Array = []
	for word in ["a", "b", "c"]:
		plain.append(_translate(word, "de_to_en"))
	assert_array(MiniBoss.kinds_in(plain, [])).is_equal(["duel"])
	var rich := plain + [_form("a", "past"), _form("a", "participle"), _form("b", "past")]
	var text := {"text": "{0} {1} {2} {3}", "gaps": []}
	for gap in [["a", "past"], ["a", "participle"], ["b", "past"], ["c", ""]]:
		text["gaps"].append({"lexeme_id": gap[0], "form": gap[1], "answer": "x", "accepted": ["x"]})
	assert_array(MiniBoss.kinds_in(rich, [text])).is_equal(MiniBoss.KINDS)
	assert_array(MiniBoss.kinds_in([], [text])).is_empty()


func test_the_boss_is_a_word_with_translation_and_forms() -> void:
	var listing := [_translate("plain"), _form("one", "a"), _translate("verb"),
		_form("verb", "a"), _form("verb", "b"), _form("verb", "c")]
	var choice := MiniBoss.choose(listing)
	assert_int(int(choice["boss"])).is_equal(2)
	assert_array(choice["splits"]).is_equal([3, 4, 5])


func test_a_word_with_a_single_form_does_not_qualify() -> void:
	var listing := [_translate("verb"), _form("verb", "a")]
	assert_dict(MiniBoss.choose(listing)).is_empty()


## Ohne Übersetzung im Pool (Expertenmodus nur Formen) gibt es keinen Boss.
func test_without_a_translation_there_is_no_boss() -> void:
	var listing := [_form("verb", "a"), _form("verb", "b")]
	assert_dict(MiniBoss.choose(listing)).is_empty()


func test_the_splits_are_capped() -> void:
	var listing := [_translate("verb")]
	for k in MiniBoss.MAX_SPLITS + 3:
		listing.append(_form("verb", "f%d" % k))
	assert_int((MiniBoss.choose(listing)["splits"] as Array).size()).is_equal(MiniBoss.MAX_SPLITS)


## Lieber aus dem Deutschen: dann ist die Lösung die Grundform.
func test_the_german_side_is_asked_first() -> void:
	var listing := [_translate("verb", "fr_to_de"), _translate("verb", "de_to_fr"),
		_form("verb", "a"), _form("verb", "b")]
	assert_int(int(MiniBoss.choose(listing)["boss"])).is_equal(1)


func test_a_word_on_the_field_comes_only_without_alternative() -> void:
	var listing := [_translate("busy"), _form("busy", "a"), _form("busy", "b"),
		_translate("free"), _form("free", "a"), _form("free", "b")]
	assert_int(int(MiniBoss.choose(listing, {"busy": true})["boss"])).is_equal(3)
	var only := listing.slice(0, 3)
	assert_int(int(MiniBoss.choose(only, {"busy": true})["boss"])).is_equal(0)


## Ein neues Wort mit der Lösung auf dem Schild ist kein Boss, solange es ein anderes gibt.
func test_a_word_with_help_comes_only_without_alternative() -> void:
	var listing := [_translate("new", "de_to_fr", true), _form("new", "a"), _form("new", "b"),
		_translate("known"), _form("known", "a"), _form("known", "b")]
	assert_int(int(MiniBoss.choose(listing)["boss"])).is_equal(3)
	assert_int(int(MiniBoss.choose(listing.slice(0, 3))["boss"])).is_equal(0)


func test_splits_land_side_by_side_inside_the_lane() -> void:
	var spots := MiniBoss.split_positions(Vector3(7.0, 0.0, -10.0), 4, 16.5, 8.0)
	assert_int(spots.size()).is_equal(4)
	for spot in spots:
		assert_float(spot.x).is_between(-8.0, 8.0)
		assert_float(spot.z).is_equal(-10.0)
	assert_float(spots[1].x - spots[0].x).is_equal_approx(MiniBoss.SPLIT_SPACING, 0.001)


## Kurz vor der Mauer getroffen: die Splitter landen weiter hinten, damit Zeit zum Tippen bleibt.
func test_splits_keep_their_distance_from_the_fortress() -> void:
	var spots := MiniBoss.split_positions(Vector3(0.0, 0.0, 15.0), 3, 16.5, 8.0)
	for spot in spots:
		assert_float(spot.z).is_equal_approx(16.5 - MiniBoss.SPLIT_MIN_DISTANCE, 0.001)


## Der Boss einer gerasteten Welle kommt wieder, solange sein Wort noch passt.
func test_the_word_of_a_rested_wave_comes_first() -> void:
	var listing := [_translate("first"), _form("first", "a"), _form("first", "b"),
		_translate("rested"), _form("rested", "a"), _form("rested", "b")]
	assert_int(int(MiniBoss.choose(listing, {}, "rested")["boss"])).is_equal(3)
	assert_int(int(MiniBoss.choose(listing, {}, "gone")["boss"])).is_equal(0)
