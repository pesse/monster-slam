extends GdUnitTestSuite
## Rasten mitten in der Welle (ADR 0020 Nachtrag) im Gerüst mit der WaveForm: was der Stand
## von der angefangenen Welle ablegt (`Fight._saved_wave` aus `WaveForm.open_wave`) und wie
## die Form sie fortsetzt (`Fight._carry_of`, `WaveForm._continue_wave`).
##
## Gefahren wird der Kampf mit einem leeren Pool (wie battle_wave_end_test): so startet
## keine Welle, und nichts landet im Lernstand des Entwicklungsprofils. Die Zähler der Welle
## setzt der Test von Hand.

const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
const NO_MATCH_TAG := "kein-tag-mit-diesem-namen"

## Ein Rastplatz mitten in der Welle, wie ihn der Wellenkampf vor dem Gerüst schrieb, nach
## dem Laden (JSON: jede Zahl ein Float).
const OLD_WAVE := {
	"remaining": 12.0, "total": 42.0, "correct": 22.0, "leaked": 3.0, "score_gained": 250.0,
	"xp": 90.0, "level_at_start": 4.0, "low_hp": 60.0, "fortress_tier": 2.0, "pace": 0.5,
	"alts": true, "damage": 0.75, "rush": 1.5, "bones": 2.0, "bones_hold": 3.5,
	"piles": [[1.5, -6.0]],
	"played": [{"prompt": "dog", "leaked": true}, {"prompt": "cat", "leaked": false}],
}

var _tags: PackedStringArray
var _scope: PackedStringArray


func before_test() -> void:
	_tags = UserSettings.selected_tags()
	_scope = UserSettings.selected_scope()
	UserSettings.set_selected_scope(PackedStringArray([]))
	UserSettings.set_selected_tags(PackedStringArray([NO_MATCH_TAG]))
	GameState.reset()


func after_test() -> void:
	UserSettings.set_selected_tags(_tags)
	UserSettings.set_selected_scope(_scope)
	GameState.reset()


func _fight() -> Fight:
	var runner := scene_runner(FIGHT_SCENE)
	await runner.simulate_frames(2)
	var fight := runner.scene() as Fight
	var until := Time.get_ticks_msec() + 5000
	while fight.frame.is_warming() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	return fight


## Eine angefangene Welle: 30 von 42 erschienen, das Feld leer, ein Zauber und ein
## Knochenhaufen wirken noch.
func _fill(form: WaveForm) -> void:
	form.set("_total", 42)
	form.set("_spawned", 30)
	form.set("_wave_correct", 22)
	form.set("_wave_leaked", 3)
	form.set("_wave_xp", 90)
	form.set("_wave_low_hp", 60)
	form.set("_score_at_start", GameState.score - 250)
	var spells: SpellCaster = form.get("_spells")
	spells.wave_pace = 0.5
	spells.wave_alts = true
	spells.wave_damage = 0.75
	spells.wave_rush = 1.5
	spells.bones_left = 2
	spells.bones_hold = 3.5
	spells.piles.append({"at": Vector3(1.5, 0.0, -6.0), "held": []})
	var played: Array[Dictionary] = [{"prompt": "dog", "leaked": true},
			{"prompt": "cat", "leaked": false}]
	form.set("_wave_played_tasks", played)


## Der Stand hat dieselben Felder, Werte und Typen, die der Wellenkampf vor dem Gerüst
## schrieb: ein alter Client liest ihn, ein neuer liest alte.
func test_the_saved_wave_is_the_one_written_before() -> void:
	var fight := await _fight()
	var form := fight.form as WaveForm
	_fill(form)
	fight.set("_tier", 2)
	fight.set("_level_at_start", 4)
	var saved: Dictionary = fight._saved_wave(form.open_wave())
	var expected := {
		"remaining": 12, "total": 42, "correct": 22, "leaked": 3, "score_gained": 250,
		"xp": 90, "level_at_start": 4, "low_hp": 60, "fortress_tier": 2, "pace": 0.5,
		"alts": true, "damage": 0.75, "rush": 1.5, "bones": 2, "bones_hold": 3.5,
		"piles": [[1.5, -6.0]],
		"played": [{"prompt": "dog", "leaked": true}, {"prompt": "cat", "leaked": false}],
	}
	assert_array(saved.keys()).contains_exactly_in_any_order(expected.keys())
	for key: String in expected:
		assert_int(typeof(saved[key])).override_failure_message(key) \
				.is_equal(typeof(expected[key]))
	assert_str(JSON.stringify(saved, "", true)).is_equal(JSON.stringify(expected, "", true))
	form.set("_finished", true)


## Läuft die Welle im Zeitraffer aus, ist nichts mehr übrig: der Abschluss rastet.
func test_a_fast_resolving_wave_has_nothing_left() -> void:
	var fight := await _fight()
	var form := fight.form as WaveForm
	_fill(form)
	form.set("_fast_resolving", true)
	assert_int(int(form.open_wave()["remaining"])).is_equal(0)
	form.set("_fast_resolving", false)
	form.set("_finished", true)


func test_the_open_wave_round_trips() -> void:
	var fight := await _fight()
	var form := fight.form as WaveForm
	_fill(form)
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(fight._saved_wave(form.open_wave())))
	_continue(form, loaded)
	_assert_continued(form)


## Ein Rastplatz von vor dem Gerüst setzt sich fort, mit allem, was die Welle mitnahm.
func test_an_old_rest_place_continues() -> void:
	var fight := await _fight()
	var form := fight.form as WaveForm
	var open := RunSave.open_wave({"next_wave": 3.0, "difficulty": 4.0, "wave": OLD_WAVE})
	assert_dict(open).is_not_empty()
	_continue(form, open)
	_assert_continued(form)
	var spells: SpellCaster = form.get("_spells")
	assert_bool(spells.wave_alts).is_true()
	assert_float(spells.wave_damage).is_equal(0.75)
	assert_float(spells.wave_rush).is_equal(1.5)
	assert_int(spells.bones_left).is_equal(2)
	assert_float(spells.bones_hold).is_equal(3.5)
	assert_array(spells.piles).has_size(1)
	assert_int(int(form.get("_wave_low_hp"))).is_less_equal(60)


## Wie `Fight._start_wave`: der Stand geht über `_carry_of` an die Form.
func _continue(form: WaveForm, saved: Dictionary) -> void:
	form.set("_wave_played_tasks", [] as Array[Dictionary])
	form.set("_wave_leaked_tasks", [] as Array[Dictionary])
	form.get("_spells").reset_wave()
	form.set("_wave_low_hp", GameState.fortress_health)
	var spawns := [{"count": 25, "interval": 2.0, "task_pool": {}}]
	form._continue_wave(Fight._carry_of(saved), spawns)
	assert_int(int(spawns[0]["count"])).is_equal(12)


func _assert_continued(form: WaveForm) -> void:
	assert_int(form.get("_total")).is_equal(42)
	assert_int(form.get("_spawned")).is_equal(30)
	assert_int(form.get("_wave_correct")).is_equal(22)
	assert_int(form.get("_wave_leaked")).is_equal(3)
	assert_int(form.get("_wave_xp")).is_equal(90)
	assert_int(GameState.score - int(form.get("_score_at_start"))).is_equal(250)
	assert_float(form.get("_spells").wave_pace).is_equal(0.5)
	assert_array(form.get("_wave_played_tasks")).has_size(2)
	assert_array(form.get("_wave_leaked_tasks")).has_size(1)
	form.set("_finished", true)
