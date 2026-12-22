extends GdUnitTestSuite
## Die Wahl der Mini-Bosse im Fenster der Buchkarte (ADR 0043). Der Schalter schreibt ins
## aktive Profil; der Wert davor wird zurückgeschrieben.

var _off: PackedStringArray


func before_test() -> void:
	_off = UserSettings.mini_boss_off()
	UserSettings.set_mini_boss_off(PackedStringArray([]))


func after_test() -> void:
	UserSettings.set_mini_boss_off(_off)


func test_without_endings_only_the_chosen_kinds_show() -> void:
	var sheet: EndingSheet = auto_free(EndingSheet.open(self, {}, [ClozeBoss.KIND_CLOZE]))
	assert_str((sheet.get_node("%Title") as Label).text).is_equal("MINI-BOSSE")
	assert_int(sheet.get_node("%MiniBossRows").get_child_count()).is_equal(1)
	assert_bool((sheet.get_node("%Summary") as Control).visible).is_false()
	assert_bool((sheet.get_node("%MiniBossHeading") as Control).visible).is_false()


func test_switching_a_kind_off_and_on_again() -> void:
	var sheet: EndingSheet = auto_free(EndingSheet.open(self, {}))
	var rows := sheet.get_node("%MiniBossRows")
	assert_int(rows.get_child_count()).is_equal(MiniBoss.KINDS.size())
	var duel := rows.get_child(MiniBoss.KINDS.find(DuelBoss.KIND)).get_node("%Toggle") as CheckBox
	assert_bool(duel.button_pressed).is_true()
	duel.button_pressed = false
	assert_array(Array(UserSettings.mini_boss_off())).is_equal([DuelBoss.KIND])
	assert_array(RunRequest.mini_boss_kinds()).not_contains([DuelBoss.KIND])
	duel.button_pressed = true
	assert_array(Array(UserSettings.mini_boss_off())).is_empty()
