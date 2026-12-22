extends GdUnitTestSuite
## Der Mini-Boss im Wellenkampf (ADR 0034): er kommt als letzter Spawn, und wer ihn trifft,
## hat seine Splitter auf dem Feld, die das Wellenende mitzählt.
##
## Gefahren wird der Kampf mit einem leeren Pool (wie battle_pause_test), Boss und Splitter
## sind erfundene Pläne ohne Erfahrung und Punkte. Gebucht wird über `_book_defeat`, nicht
## über eine Antwort: so landet nichts im Lernstand des Entwicklungsprofils.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
const NO_MATCH_TAG := "kein-tag-mit-diesem-namen"

var _tags: PackedStringArray
var _scope: PackedStringArray


func before_test() -> void:
	_tags = UserSettings.selected_tags()
	_scope = UserSettings.selected_scope()
	UserSettings.set_selected_scope(PackedStringArray([]))
	UserSettings.set_selected_tags(PackedStringArray([NO_MATCH_TAG]))


func after_test() -> void:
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


func _plan(id: String, role: String) -> Dictionary:
	return {
		"task": {"learnable_id": "zz:" + id, "source_id": "zz.verb", "prompt": id,
			"accepted_answers": [id], "task_type": "translate", "mini_boss": role},
		"monster_def": ContentRegistry.get_entry("monsters", "monster.skeleton_minion"),
		"speed": 35.0, "damage": 10, "reward": 0, "xp": 0, "mastered": false, "gap": 0.0,
	}


func _auras(battle: Node) -> Array:
	return battle.get_children().filter(func(n: Node) -> bool: return n is BossAura)


func _past_the_announcement() -> void:
	await get_tree().create_timer(MiniBoss.ANNOUNCE_LEAD + 0.3).timeout


func test_the_boss_bursts_into_its_splits() -> void:
	var battle := await _battle()
	battle.set("_mini_boss", {"boss": _plan("boss", Monster.MINI_BOSS),
		"splits": [_plan("a", Monster.MINI_SPLIT), _plan("b", Monster.MINI_SPLIT),
			_plan("c", Monster.MINI_SPLIT)]})
	battle.set("_total", 1)
	battle.set("_spawned", 0)
	var auras := _auras(battle).size()
	battle._spawn_mini_boss(battle.get("_wave_gen"))
	# Erst die Ankündigung: das Zeichen steht, der Boss noch nicht.
	var active: Array = battle.get("_active")
	assert_int(active.size()).is_equal(0)
	assert_int(_auras(battle).size()).is_equal(auras + 1)
	await _past_the_announcement()
	assert_int(active.size()).is_equal(1)
	var boss: Monster = active[0]
	boss.position.z = 15.0
	battle._book_defeat(boss)
	assert_int(active.size()).is_equal(3)
	assert_int(battle.get("_total")).is_equal(4)
	assert_int(battle.get("_spawned")).is_equal(4)
	for split: Monster in active:
		assert_str(str(split.task["mini_boss"])).is_equal(Monster.MINI_SPLIT)
		assert_float(split.position.z).is_less_equal(battle.GOAL_Z - MiniBoss.SPLIT_MIN_DISTANCE)
	# Das Feld ist nicht leer: die Welle läuft weiter.
	battle._check_end()
	assert_bool(battle.get("_finished")).is_false()
	boss.queue_free()
	battle.set("_finished", true)


## Besiegt ist er mit dem letzten Splitter; ohne fehlerfrei, wenn einer durchkam (ADR 0043).
func test_the_last_split_wins_and_a_leaked_one_spoils_flawless() -> void:
	var battle := await _battle()
	var wins: Array = []
	var note := func(kind: String, flawless: bool) -> void: wins.append([kind, flawless])
	EventBus.mini_boss_won.connect(note)
	battle.set("_mini_boss", {"splits": [_plan("a", Monster.MINI_SPLIT),
		_plan("b", Monster.MINI_SPLIT)]})
	battle._split_mini_boss(Vector3(0.0, 0.0, 15.0))
	var active: Array = battle.get("_active")
	var first: Monster = active[0]
	var second: Monster = active[1]
	battle._book_defeat(first)
	assert_array(wins).is_empty()
	battle._split_resolved(second, true)
	battle._book_defeat(second)
	EventBus.mini_boss_won.disconnect(note)
	assert_array(wins).is_equal([[ClozeBoss.KIND_FORMS, false]])
	first.queue_free()
	second.queue_free()
	battle.set("_finished", true)


## Ohne Plan fällt der Boss aus dem Soll, sonst wartete das Wellenende auf ihn.
func test_a_missing_boss_leaves_the_count() -> void:
	var battle := await _battle()
	battle.set("_mini_boss", {})
	battle.set("_total", 1)
	battle.set("_spawned", 1)
	await battle._spawn_mini_boss(battle.get("_wave_gen"))
	assert_int(battle.get("_total")).is_equal(0)
	battle.set("_finished", true)


## Endet die Welle während der Ankündigung, kommt kein Boss mehr, und sein Zeichen geht.
func test_an_announcement_of_a_past_wave_comes_to_nothing() -> void:
	var battle := await _battle()
	battle.set("_mini_boss", {"boss": _plan("boss", Monster.MINI_BOSS), "splits": []})
	battle.set("_total", 1)
	var before := _auras(battle)
	battle._spawn_mini_boss(battle.get("_wave_gen"))
	var aura: Node = _auras(battle).filter(func(n: Node) -> bool: return not before.has(n))[0]
	battle.set("_wave_gen", int(battle.get("_wave_gen")) + 1)
	await _past_the_announcement()
	await get_tree().process_frame
	assert_int((battle.get("_active") as Array).size()).is_equal(0)
	assert_bool(is_instance_valid(aura)).is_false()
	battle.set("_finished", true)


## Rasten merkt sich den Boss, solange er nicht zersprungen ist (ADR 0034, Punkt 5).
func test_a_rest_keeps_the_boss_until_it_bursts() -> void:
	var battle := await _battle()
	battle.set("_mini_boss", {"boss": _plan("boss", Monster.MINI_BOSS),
		"splits": [_plan("a", Monster.MINI_SPLIT), _plan("b", Monster.MINI_SPLIT)],
		"word": "zz.verb"})
	battle.set("_total", 1)
	battle.set("_spawned", 0)
	assert_dict(battle.open_wave()["mini_boss"]).is_equal(
			{"kind": ClozeBoss.KIND_FORMS, "id": "zz.verb"})
	battle._spawn_mini_boss(battle.get("_wave_gen"))
	await _past_the_announcement()
	var active: Array = battle.get("_active")
	assert_dict(battle.open_wave()["mini_boss"]).is_not_empty()
	var boss: Monster = active[0]
	boss.position.z = 15.0
	battle._book_defeat(boss)
	assert_bool(battle.open_wave().has("mini_boss")).is_false()
	boss.queue_free()
	battle.set("_finished", true)
