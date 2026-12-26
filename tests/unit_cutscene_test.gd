extends GdUnitTestSuite
## Die Cutscene für eine ganz gemeisterte Unit (UnitCutscene, CutscenePlayer, ADR 0044).

const PLAYER := preload("res://scenes/cutscenes/cutscene_player.tscn")
const PLAN := "res://scenes/cutscenes/plan.tscn"
const FIGHT := "res://scenes/battle/fight.tscn"
const AREA := preload("res://scenes/ui/area_map.tscn")
## Ein Buch mit einer Unit und einem Wort, dazu das Profil der Tests.
const BOOK := "zz-cutscene"
const WORD := "lex.zz.cutscene"
const PROFILE := "zz-cutscene-test"

var _profile := ""


## Eine Form, die nur Wellen beginnt und beendet.
class PlainForm extends FightForm:
	func describe() -> Dictionary:
		return FightKinds.RAMPART

	func fortress_tier() -> int:
		return 0

	func show_fortress(_tier: int, _grown_hp: int) -> void:
		pass

	func start_run(_bonuses: Dictionary, _carry: Dictionary) -> bool:
		return true

	func run_carry() -> Dictionary:
		return {}

	func warm_up() -> void:
		pass

	func zoom(_factor: float) -> void:
		pass

	func start_wave(_number: int, _carry: Dictionary) -> void:
		pass

	func set_input_enabled(_on: bool) -> void:
		pass

	func open_wave() -> Dictionary:
		return {"correct": 1, "missed": 0, "score": 1, "xp": 0, "damaged": false, "played": [],
				"remaining": 0, "total": 1}

	func presentation() -> Dictionary:
		return {}

	func slot_content(_slot: StringName) -> Control:
		return null


func before() -> void:
	MapLayout.save(BOOK, {"cutscenes": {"1": {"scene": "plan"}}})


func after() -> void:
	DirAccess.remove_absolute(MapLayout.json_path(BOOK))
	DirAccess.remove_absolute(MapLayout.dir_of(BOOK))


func before_test() -> void:
	_profile = AchievementBook.player_id
	AchievementBook.player_id = PROFILE
	AchievementBook._load()
	ContentRegistry.lexemes[WORD] = {"id": WORD, "type": "noun", "book": BOOK, "unit": 1,
			"language": "en", "translations": {"de": ["Plan"], "en": ["plan"]}}


func after_test() -> void:
	ContentRegistry.lexemes.erase(WORD)
	_master(false)
	RunRequest.start_expert()
	var path := "user://progress/%s_achievements.json" % PROFILE
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	AchievementBook.player_id = _profile
	AchievementBook._load()


func _master(on: bool) -> void:
	for direction in ["de_to_en", "en_to_de"]:
		var id := "translate:%s:%s" % [direction, WORD]
		if on:
			PlayerProgress._records[id] = {"confidence": 1.0}
		else:
			PlayerProgress._records.erase(id)


func _player_in(node: Node) -> CutscenePlayer:
	for child in node.get_children():
		if child is CutscenePlayer:
			return child
	return null


func test_a_cutscene_is_due_once_when_the_unit_is_full() -> void:
	assert_bool(UnitCutscene.is_due(BOOK, 1)).is_false()
	_master(true)
	assert_bool(UnitCutscene.is_due(BOOK, 1)).is_true()
	assert_bool(UnitCutscene.is_due(BOOK, 2)).is_false()
	AchievementBook.note_cutscene(BOOK, 1)
	assert_bool(UnitCutscene.is_due(BOOK, 1)).is_false()


## Nach der gewonnenen Welle: erst die Cutscene, dann das Ergebnis.
func test_a_won_wave_shows_the_cutscene_before_the_result() -> void:
	_master(true)
	RunRequest.start_level({"book": BOOK, "unit": 1})
	var form := PlainForm.new()
	var fight: Fight = (load(FIGHT) as PackedScene).instantiate()
	fight.form = form
	fight.auto_start = false
	fight.book_results = true
	fight.profile = PROFILE
	add_child(fight)
	fight.begin()
	form.wave_finished.emit(form.open_wave())
	await get_tree().process_frame
	var player := _player_in(fight)
	var stats := fight.get_node("%WaveStats") as Control
	assert_object(player).is_not_null()
	assert_bool(stats.visible).is_false()
	await player.started
	assert_bool(AchievementBook.is_unlocked(Achievements.cutscene_id(BOOK, 1))).is_true()
	player._ended.emit()
	await player.finished
	await get_tree().process_frame
	assert_bool(stats.visible).is_true()
	fight.free()
	DirAccess.remove_absolute(RunSave.path(PROFILE))
	GameState.reset()


func test_the_map_makes_up_for_a_missed_cutscene_and_offers_it_again() -> void:
	_master(true)
	MapSelection.book = BOOK
	MapSelection.unit = 1
	# Andere Tests verlassen einen Kampf; die Karte zoomte sonst erst.
	MapSelection.zoom_in = false
	MapSelection.zoom_out = false
	var area: Control = auto_free(AREA.instantiate())
	add_child(area)
	var button := area.get_node("%CutsceneButton") as Button
	var player := _player_in(area)
	assert_object(player).is_not_null()
	await player.started
	player._ended.emit()
	await player.finished
	await get_tree().process_frame
	assert_bool(button.visible).is_true()
	remove_child(area)


func test_the_map_offers_a_seen_cutscene_and_in_debug_every_one() -> void:
	assert_bool(UnitCutscene.is_offered(BOOK, 1, false)).is_false()
	assert_bool(UnitCutscene.is_offered(BOOK, 1, true)).is_true()
	assert_bool(UnitCutscene.is_offered(BOOK, 2, true)).is_false()
	AchievementBook.note_cutscene(BOOK, 1)
	assert_bool(UnitCutscene.is_offered(BOOK, 1, false)).is_true()


## Beim ersten Mal steht sofort der Ladebalken da, vorbereitet nicht.
func test_an_unprepared_cutscene_shows_the_loading_bar_at_once() -> void:
	CutscenePlayer._prepared.clear()
	for prepared in [false, true]:
		CutscenePlayer.play_unit(self, BOOK, 1)
		var player := _player_in(self)
		assert_bool(player._loading.modulate.a > 0.0).is_equal(not prepared)
		await player.started
		assert_bool(player._loading.visible).is_false()
		player._ended.emit()
		await player.finished
		await get_tree().process_frame


func test_preparing_reports_its_progress() -> void:
	CutscenePlayer._prepared.clear()
	var seen: Array[float] = []
	await CutscenePlayer.prepare(self, BOOK, 1, func(k: float) -> void: seen.append(k))
	var sorted := seen.duplicate()
	sorted.sort()
	assert_array(seen).is_equal(sorted)
	assert_float(seen[-1]).is_equal_approx(1.0, 0.001)


## Der Debug-Knopf schaltet nichts frei: die Belohnung kommt später trotzdem.
func test_playing_it_early_leaves_it_unseen() -> void:
	CutscenePlayer.play_unit(self, BOOK, 1)
	var player := _player_in(self)
	await player.started
	assert_bool(AchievementBook.cutscene_seen(BOOK, 1)).is_false()
	player._ended.emit()
	await player.finished
	await get_tree().process_frame
	_master(true)
	assert_bool(UnitCutscene.is_due(BOOK, 1)).is_true()


func test_only_a_full_unit_is_complete() -> void:
	assert_bool(UnitCutscene.is_complete({"total": 40, "done": 39})).is_false()
	assert_bool(UnitCutscene.is_complete({"total": 40, "done": 40})).is_true()
	assert_bool(UnitCutscene.is_complete({"total": 0, "done": 0})).is_false()
	assert_bool(UnitCutscene.is_complete({})).is_false()


func test_a_unit_is_near_from_three_quarters_on() -> void:
	assert_bool(UnitCutscene.is_near({"total": 40, "done": 29})).is_false()
	assert_bool(UnitCutscene.is_near({"total": 40, "done": 30})).is_true()
	assert_bool(UnitCutscene.is_near({})).is_false()


func test_preparing_shows_nothing_and_leaves_nothing() -> void:
	CutscenePlayer._prepared.clear()
	await CutscenePlayer.prepare(self, BOOK, 1)
	await get_tree().process_frame
	assert_bool(CutscenePlayer._prepared.has(PLAN)).is_true()
	assert_object(_player_in(self)).is_null()
	assert_bool(AchievementBook.cutscene_seen(BOOK, 1)).is_false()


func test_the_name_comes_from_the_block_of_the_map() -> void:
	var block := {"1": {"scene": "plan", "title": "Verlaufen"}, "3": {"scene": "plan"}}
	assert_str(UnitCutscene.id_in(block, 1)).is_equal("plan")
	assert_str(UnitCutscene.id_in(block, 2)).is_empty()
	assert_str(UnitCutscene.title_in(block, 1)).is_equal("Verlaufen")
	assert_str(UnitCutscene.title_in(block, 3)).is_equal(UnitCutscene.DEFAULT_TITLE)
	assert_str(UnitCutscene.id_in(null, 1)).is_empty()


## Jeder Eintrag in map.json hat eine Szene, ein Erfolgsbild und einen eigenen Titel.
func test_every_cutscene_of_the_maps_is_complete() -> void:
	var titles := {}
	for book in DirAccess.get_directories_at("res://assets/maps"):
		var block: Dictionary = MapLayout.data(book).get("cutscenes", {})
		for unit: String in block:
			var path := UnitCutscene.scene_path(UnitCutscene.id_in(block, int(unit)))
			assert_bool(ResourceLoader.exists(path)).override_failure_message(
					"%s/%s: %s fehlt" % [book, unit, path]).is_true()
			assert_object(Achievements.icon("cutscene_" + UnitCutscene.id_in(block, int(unit)))).is_not_null()
			if book != BOOK:
				var title := UnitCutscene.title_in(block, int(unit))
				assert_str(title).is_not_equal(UnitCutscene.DEFAULT_TITLE)
				assert_bool(titles.has(title)).override_failure_message(title).is_false()
				titles[title] = true


func test_the_stage_names_its_cuts() -> void:
	var stage: CutsceneStage = auto_free((load(PLAN) as PackedScene).instantiate())
	add_child(stage)
	assert_bool(stage.flow.has_animation(CutsceneStage.CLIP)).is_true()
	assert_int(stage.cut_times().size()).is_greater(3)
	assert_float(stage.cut_times()[0]).is_equal(0.0)


func test_a_key_skips_only_after_the_grace_time() -> void:
	var was_off := get_viewport().disable_3d
	var player: CutscenePlayer = auto_free(PLAYER.instantiate())
	add_child(player)
	var seen := {"started": 0, "finished": 0}
	player.started.connect(func() -> void: seen["started"] += 1)
	player.finished.connect(func() -> void: seen["finished"] += 1)
	player.play(PLAN)
	while seen["started"] == 0:
		await get_tree().process_frame
	assert_bool(get_viewport().disable_3d).is_true()
	assert_bool(Music.held).is_true()
	player._input(_enter())
	await get_tree().create_timer(0.5).timeout
	assert_int(seen["finished"]).is_equal(0)
	await get_tree().create_timer(CutscenePlayer.SKIP_GRACE_S).timeout
	player._input(_enter())
	await get_tree().create_timer(CutscenePlayer.FADE_S * 2.0 + 0.6).timeout
	assert_int(seen["finished"]).is_equal(1)
	assert_bool(Music.held).is_false()
	assert_int(seen["started"]).is_equal(1)
	assert_bool(get_viewport().disable_3d).is_equal(was_off)


func test_a_missing_scene_ends_without_starting() -> void:
	var player: CutscenePlayer = auto_free(PLAYER.instantiate())
	add_child(player)
	var seen := {"started": 0}
	player.started.connect(func() -> void: seen["started"] += 1)
	await assert_error(func() -> void: await player.play("res://scenes/cutscenes/nope.tscn")) \
			.is_push_error("Cutscene fehlt: res://scenes/cutscenes/nope.tscn")
	assert_int(seen["started"]).is_equal(0)


func _enter() -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.physical_keycode = KEY_ENTER
	event.pressed = true
	return event
