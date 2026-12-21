extends GdUnitTestSuite
## Der Lückentext-Boss im Wellenkampf (ADR 0041): der Golem bleibt stehen, die Zeit steht bis
## zur Abgabe, und jede Lücke zählt wie ein Monster.
##
## Gefahren wird der Kampf mit einem leeren Pool (wie battle_mini_boss_test), Text und Pläne
## sind erfunden. Die Buchung schreibt in den Lernstand; die erfundenen Aufgaben werden danach
## wieder entfernt.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
const NO_MATCH_TAG := "kein-tag-mit-diesem-namen"
const IDS := ["zz:cloze:a", "zz:cloze:b", "zz:cloze:c", "zz:cloze:d"]

var _tags: PackedStringArray
var _scope: PackedStringArray


func before_test() -> void:
	_tags = UserSettings.selected_tags()
	_scope = UserSettings.selected_scope()
	UserSettings.set_selected_scope(PackedStringArray([]))
	UserSettings.set_selected_tags(PackedStringArray([NO_MATCH_TAG]))


func after_test() -> void:
	get_tree().paused = false
	var records: Dictionary = PlayerProgress.get("_records")
	for id in IDS:
		records.erase(id)
	UserSettings.set_selected_tags(_tags)
	UserSettings.set_selected_scope(_scope)
	GameState.reset()


func _battle() -> WaveForm:
	var runner := scene_runner(FIGHT_SCENE)
	await runner.simulate_frames(2)
	var fight := runner.scene() as Fight
	var until := Time.get_ticks_msec() + 5000
	while fight.frame.is_warming() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	var battle := fight.form
	battle.set("_finished", false)
	battle.set_input_enabled(true)
	return battle


func _plan(i: int) -> Dictionary:
	return {
		"task": {"learnable_id": IDS[i], "source_id": "zz.cloze.%d" % i, "prompt": "p%d" % i,
			"accepted_answers": ["w%d" % i], "task_type": "translate"},
		"monster_def": ContentRegistry.get_entry("monsters", "monster.skeleton_minion"),
		"speed": 35.0, "damage": 7, "reward": 0, "xp": 0, "mastered": false, "gap": 0.0,
	}


func _mini_boss() -> Dictionary:
	var gaps: Array = []
	var plans: Array = []
	for i in IDS.size():
		gaps.append({"lexeme_id": "zz.cloze.%d" % i, "hint": "h%d" % i, "answer": "w%d" % i,
				"accepted": ["w%d" % i]})
		plans.append(_plan(i))
	return {
		"cloze": {"id": "cloze.zz", "text": "Erst {0}, dann {1}, {2} und {3}.", "gaps": gaps},
		"gaps": plans,
		"golem": {"monster_def": ContentRegistry.get_entry("monsters", ClozeBoss.MONSTER_ID),
			"task": {"prompt": "Lückentext", "mini_boss": Monster.MINI_CLOZE}},
	}


## Bringt den Golem aufs Feld, gleich an seinen Haltepunkt, und wartet, bis die Tafel steht.
func _golem_at_stop(battle: WaveForm) -> Monster:
	battle.set("_mini_boss", _mini_boss())
	battle.set("_total", IDS.size())
	battle.set("_spawned", 0)
	battle._spawn_mini_boss(battle.get("_wave_gen"))
	await get_tree().create_timer(MiniBoss.ANNOUNCE_LEAD + 0.3).timeout
	var golem: Monster = battle.get("_golem")
	golem.position.z = battle.SPAWN_Z + ClozeBoss.RUN_DISTANCE
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().create_timer(ClozeBoss.STAND_BEFORE_PANEL + 0.2).timeout
	return golem


func test_the_golem_is_no_target() -> void:
	var battle := await _battle()
	var golem := await _golem_at_stop(battle)
	assert_object(golem).is_not_null()
	assert_array(battle.get("_active")).is_empty()
	battle._close_cloze()
	battle.set("_finished", true)


func test_the_time_stands_until_the_text_is_handed_in() -> void:
	var battle := await _battle()
	await _golem_at_stop(battle)
	var panel: ClozePanel = battle.get("_cloze_panel")
	assert_bool(get_tree().paused).is_true()
	assert_bool(panel.is_open()).is_true()
	assert_bool(battle.is_busy()).is_true()
	battle._on_cloze_submitted(["w0", "w1", "falsch", ""])
	# Die Auflösung steht noch: die Zeit auch.
	assert_bool(get_tree().paused).is_true()
	var hp := GameState.fortress_health
	battle._on_cloze_closed()
	assert_bool(get_tree().paused).is_false()
	assert_int(battle.get("_spawned")).is_equal(IDS.size())
	assert_int(battle.get("_wave_correct")).is_equal(2)
	assert_int(battle.get("_wave_leaked")).is_equal(2)
	assert_int(GameState.fortress_health).is_equal(hp - 14)
	assert_bool(PlayerProgress.record_of(IDS[0])["last_correct"]).is_true()
	assert_bool(PlayerProgress.record_of(IDS[3])["last_correct"]).is_false()
	assert_object(battle.get("_golem")).is_null()
	battle.set("_finished", true)


func test_a_rest_on_the_board_books_nothing() -> void:
	var battle := await _battle()
	await _golem_at_stop(battle)
	battle.stop_wave()
	assert_bool((battle.get("_cloze_panel") as ClozePanel).is_open()).is_false()
	assert_int(battle.get("_spawned")).is_equal(0)
	assert_dict(PlayerProgress.record_of(IDS[0])).is_empty()
	# Der Text bleibt offen: die fortgesetzte Welle bringt den Golem mit ihm wieder.
	var open := battle.open_wave()
	assert_dict(open["mini_boss"]).is_equal({"kind": ClozeBoss.KIND_CLOZE, "id": "cloze.zz"})
	assert_int(int(open["remaining"])).is_equal(IDS.size())


## Zum Wellenbeginn steht der Golem schon gebaut bereit, still und ohne Schild; sein Auftritt
## nimmt genau ihn.
func test_the_golem_is_built_before_he_appears() -> void:
	var battle := await _battle()
	battle.set("_mini_boss", _mini_boss())
	battle._prebuild_golem()
	var spare: Monster = battle.get("_golem_spare")
	assert_object(spare).is_not_null()
	assert_int(spare.process_mode).is_equal(Node.PROCESS_MODE_DISABLED)
	assert_bool(spare.is_in_group(Monster.PLATE_GROUP)).is_false()
	battle.set("_total", IDS.size())
	battle.set("_spawned", 0)
	battle._spawn_mini_boss(battle.get("_wave_gen"))
	await get_tree().create_timer(MiniBoss.ANNOUNCE_LEAD + 0.2).timeout
	assert_object(battle.get("_golem")).is_same(spare)
	assert_bool(spare.is_in_group(Monster.PLATE_GROUP)).is_true()
	assert_bool(spare.visible).is_true()
	assert_object(battle.get("_golem_spare")).is_null()
	battle._clear_active_monsters()
	battle.set("_finished", true)
