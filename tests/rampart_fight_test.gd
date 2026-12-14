extends GdUnitTestSuite
## Der Wehrgang (scenes/battle/rampart_fight.tscn, ADR 0035) — mit erfundenen Begriffen,
## ohne Buchung in Lernstand, Erfahrung und Wallet.

const SCENE := "res://scenes/battle/rampart_fight.tscn"

var _fight: Control


func _terms() -> Array:
	var out: Array = []
	for id in ["a", "b", "c", "d", "e", "f"]:
		out.append({"id": "term.zz.%s" % id, "term": "Begriff %s" % id,
				"definition": "Beschreibung %s" % id, "topic": "topic.zz.t"})
	return out


func _build() -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin(_terms())


## Die erste falsche, noch nicht gesperrte Karte des gewählten Monsters.
func _wrong_index() -> int:
	var answer := int(_fight.selected_question()["answer"])
	for i in 4:
		if i != answer and not _fight.is_locked(i):
			return i
	return -1


func test_a_wave_puts_five_monsters_up() -> void:
	_build()
	assert_int(_fight.standing()).is_equal(5)
	assert_int((_fight.selected_question()["options"] as Array).size()).is_equal(4)


func test_a_wrong_card_hurts_the_wall_and_the_monster_stays() -> void:
	_build()
	var wrong := _wrong_index()
	await _fight.choose(wrong)
	assert_int(_fight.hp).is_equal(_fight.WALL_HP - _fight.MISS_DAMAGE)
	assert_int(_fight.standing()).is_equal(5)
	assert_array(_fight.booked).has_size(1)
	assert_bool(_fight.booked[0]["correct"]).is_false()


## Nur der erste Versuch je Monster zählt; ein späterer Treffer bucht nichts mehr.
func test_only_the_first_try_is_booked() -> void:
	_build()
	var q: Dictionary = _fight.selected_question()
	var wrong := _wrong_index()
	await _fight.choose(wrong)
	# Nach dem Fehlschuss wandert die Auswahl weiter; zurück zum selben Monster.
	while _fight.selected_question()["learnable_id"] != q["learnable_id"]:
		_fight._select(_fight._next_slot(_fight._selected, 1))
	assert_bool(_fight.is_locked(wrong)).is_true()
	await _fight.choose(wrong)
	assert_array(_fight.booked).has_size(1)
	await _fight.choose(int(q["answer"]))
	assert_array(_fight.booked).has_size(1)
	assert_int(_fight.standing()).is_equal(4)


func test_a_right_card_fells_the_monster() -> void:
	_build()
	var q: Dictionary = _fight.selected_question()
	await _fight.choose(int(q["answer"]))
	assert_int(_fight.standing()).is_equal(4)
	assert_int(_fight.hp).is_equal(_fight.WALL_HP)
	assert_bool(_fight.booked[0]["correct"]).is_true()


func test_the_wall_falls() -> void:
	_build()
	for _i in _fight.WALL_HP / _fight.MISS_DAMAGE:
		await _fight.choose(_wrong_index())
	assert_bool(_fight.over()).is_true()
	assert_int(_fight.hp).is_equal(0)


func test_no_terms_no_monsters() -> void:
	_fight = auto_free(load(SCENE).instantiate())
	_fight.auto_start = false
	_fight.book_results = false
	add_child(_fight)
	_fight.begin([])
	assert_int(_fight.standing()).is_equal(0)
