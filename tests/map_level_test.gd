extends GdUnitTestSuite
## Die Level einer Unit auf der Gebietskarte und ihre Stufe (MapLevel, FortressTier.part_tiers).


func _keys(levels: Array) -> Array:
	return levels.map(func(l): return l["key"])


func test_four_parts_give_six_levels() -> void:
	var levels := MapLevel.levels_for("access4", 2, 4)
	assert_array(_keys(levels)).is_equal(["t1", "t2", "t3", "t4", "all", "boss"])
	assert_array(levels[0]["scope"]).is_equal(["access4/2/1"])
	assert_array(levels[4]["scope"]).is_equal(["access4/2"])
	assert_array(levels[5]["scope"]).is_equal(["access4/2"])


func test_two_parts_keep_the_whole_unit_level() -> void:
	assert_array(_keys(MapLevel.levels_for("access4", 2, 2))).is_equal(["t1", "t2", "all", "boss"])


## Bei nur einem Teil wäre „Gesamt" dasselbe Level noch einmal.
func test_one_part_drops_the_whole_unit_level() -> void:
	assert_array(_keys(MapLevel.levels_for("access4", 2, 1))).is_equal(["t1", "boss"])


func test_no_words_no_levels() -> void:
	assert_array(MapLevel.levels_for("access4", 2, 0)).is_empty()


func _lexeme(id: String, unit: int) -> Dictionary:
	return {"id": id, "book": "b", "unit": unit, "tags": []}


## Teil 1 hat 4 Wörter, 2 gemeistert (50 % -> Stufe 2), Teil 2 hat 4, keines gemeistert.
func test_part_tiers_count_each_part_on_its_own() -> void:
	var lexemes: Array = []
	var parts := {}
	for i in 8:
		var id := "w%d" % i
		lexemes.append(_lexeme(id, 1))
		parts[id] = 1 if i < 4 else 2
	var mastered := {"w0": true, "w1": true}
	var tiers := FortressTier.part_tiers(lexemes, mastered, func(id): return int(parts.get(id, 0)))
	assert_int(int(tiers["b/1/1"]["done"])).is_equal(2)
	assert_int(int(tiers["b/1/1"]["tier"])).is_equal(2)
	assert_int(int(tiers["b/1/2"]["tier"])).is_equal(0)
	assert_int(int(tiers["b/1/2"]["total"])).is_equal(4)


func test_part_tiers_skip_words_without_translation_and_without_part() -> void:
	var lexemes := [
		_lexeme("a", 1),
		{"id": "x", "book": "b", "unit": 1, "tags": [], "excluded_task_types": ["translate"]},
		_lexeme("loose", 1),
	]
	var parts := {"a": 1, "x": 1}
	var tiers := FortressTier.part_tiers(lexemes, {}, func(id): return int(parts.get(id, 0)))
	assert_int(int(tiers["b/1/1"]["total"])).is_equal(1)


## Gesamt ist die Unit selbst; der Boss hat keine Stufe.
func test_tier_of_reads_part_unit_and_boss() -> void:
	var levels := MapLevel.levels_for("b", 1, 2)
	var units := {"b/1": {"tier": 3, "done": 7, "total": 10}}
	var parts := {"b/1/2": {"tier": 1, "done": 1, "total": 5}}
	assert_int(MapLevel.tier_of(levels[0], units, parts)).is_equal(0)
	assert_int(MapLevel.tier_of(levels[1], units, parts)).is_equal(1)
	assert_int(MapLevel.tier_of(levels[2], units, parts)).is_equal(3)
	assert_int(MapLevel.tier_of(levels[3], units, parts)).is_equal(0)
	assert_dict(MapLevel.counts_of(levels[2], units, parts)).is_equal({"done": 7, "total": 10})


# --- Auswahl auf der Gebietskarte ----------------------------------------------

func test_parts_are_marked_together_in_play_order() -> void:
	var levels := MapLevel.levels_for("b", 1, 4)
	var picked := MapLevel.toggle(levels, [], "t3")
	picked = MapLevel.toggle(levels, picked, "t2")
	assert_array(picked).is_equal(["t2", "t3"])
	assert_array(MapLevel.toggle(levels, picked, "t3")).is_equal(["t2"])


## Gesamt und Boss stehen allein: sie ersetzen die Auswahl, ein Teil nimmt sie heraus.
func test_whole_unit_and_boss_stand_alone() -> void:
	var levels := MapLevel.levels_for("b", 1, 4)
	assert_array(MapLevel.toggle(levels, ["t1", "t2"], "all")).is_equal(["all"])
	assert_array(MapLevel.toggle(levels, ["all"], "boss")).is_equal(["boss"])
	assert_array(MapLevel.toggle(levels, ["boss"], "t4")).is_equal(["t4"])
	assert_array(MapLevel.toggle(levels, ["boss"], "boss")).is_empty()


func test_several_parts_play_as_one_level_with_all_their_scopes() -> void:
	var levels := MapLevel.levels_for("b", 1, 4)
	var level := MapLevel.combine(levels, ["t2", "t3"])
	assert_str(str(level["kind"])).is_equal(MapLevel.KIND_PART)
	assert_array(level["scope"]).is_equal(["b/1/2", "b/1/3"])
	assert_array(level["keys"]).is_equal(["t2", "t3"])
	assert_str(str(level["label"])).is_equal("Teil 2 + 3")
	assert_int(int(level["unit"])).is_equal(1)


func test_a_single_mark_plays_its_own_level() -> void:
	var levels := MapLevel.levels_for("b", 1, 4)
	var boss := MapLevel.combine(levels, ["boss"])
	assert_str(str(boss["kind"])).is_equal(MapLevel.KIND_BOSS)
	assert_array(boss["scope"]).is_equal(["b/1"])
	assert_array(boss["keys"]).is_equal(["boss"])
	assert_dict(MapLevel.combine(levels, [])).is_empty()


const ONE_TOPIC := [{"id": "topic.a", "title": "A"}]
const TOPICS := [{"id": "topic.a", "title": "A"}, {"id": "topic.b", "title": "B"},
		{"id": "topic.c", "title": "C"}]


## Der Wehrgang (ADR 0035) steht vor dem Boss, allein, und eine Unit nur mit Begriffen hat
## nur ihn.
func test_terms_add_the_rampart_before_the_boss() -> void:
	var levels := MapLevel.levels_for("gk10", 1, 2, [], ONE_TOPIC)
	assert_array(_keys(levels)).is_equal(["t1", "t2", "all", "rampart", "boss"])
	assert_str(levels[3]["kind"]).is_equal(MapLevel.KIND_RAMPART)
	assert_array(levels[3]["scope"]).is_equal(["gk10/1"])
	assert_array(levels[3]["topics"]).is_empty()


func test_terms_only_give_just_the_rampart() -> void:
	assert_array(_keys(MapLevel.levels_for("gk10", 1, 0, [], ONE_TOPIC))).is_equal(["rampart"])


## Ab zwei Themen hat jedes seinen Wehrgang, wie die Teile, und einer fragt alle.
func test_each_topic_gets_its_own_rampart() -> void:
	var levels := MapLevel.levels_for("gk10", 1, 0, [], TOPICS)
	assert_array(_keys(levels)).is_equal(["rampart/topic.a", "rampart/topic.b",
			"rampart/topic.c", "rampart"])
	assert_array(levels[1]["topics"]).is_equal(["topic.b"])
	assert_str(levels[1]["label"]).is_equal("B")


## Ohne Themenpunkte auf der Karte (`split_topics` aus) bleibt es bei dem einen Wehrgang.
func test_unsplit_topics_keep_one_rampart() -> void:
	assert_array(_keys(MapLevel.levels_for("gk10", 1, 0, [], TOPICS, false))).is_equal(["rampart"])


## Themen lassen sich zusammen wählen, nicht mit Teilen; der über alle steht allein.
func test_topic_ramparts_combine_among_themselves() -> void:
	var levels := MapLevel.levels_for("gk10", 1, 2, [], TOPICS)
	var picked := MapLevel.toggle(levels, ["rampart/topic.a"], "rampart/topic.c")
	assert_array(picked).is_equal(["rampart/topic.a", "rampart/topic.c"])
	var level := MapLevel.combine(levels, picked)
	assert_str(str(level["kind"])).is_equal(MapLevel.KIND_RAMPART)
	assert_array(level["topics"]).is_equal(["topic.a", "topic.c"])
	assert_str(str(level["label"])).is_equal("A + C")
	assert_array(MapLevel.toggle(levels, picked, "t1")).is_equal(["t1"])
	assert_array(MapLevel.toggle(levels, ["t1"], "rampart/topic.b")).is_equal(["rampart/topic.b"])
	assert_array(MapLevel.toggle(levels, picked, "rampart")).is_equal(["rampart"])
