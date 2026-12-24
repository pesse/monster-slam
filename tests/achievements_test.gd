extends GdUnitTestSuite
## Erfolge (Achievements, AchievementBook, Issue #74): die Regeln über Fakten, das Nachtragen
## schon erfüllter Erfolge und die Datei auf einem `zz-`-Profil.

const BOOK := preload("res://src/progression/achievement_book.gd")
const PROFILE := "zz-achievements-test"
const TOAST := preload("res://scenes/ui/achievement_toast.tscn")
const ROW := preload("res://scenes/ui/achievement_row.tscn")


func after_test() -> void:
	var path := "user://progress/%s_achievements.json" % PROFILE
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _book() -> Node:
	var book: Node = auto_free(BOOK.new())
	book.player_id = PROFILE
	book._load()
	return book


func test_catalog_ids_are_unique_and_words_come_per_language() -> void:
	var catalog := Achievements.catalog(["en", "fr"])
	var ids := {}
	for entry: Dictionary in catalog:
		assert_bool(ids.has(entry["id"])).override_failure_message(str(entry["id"])).is_false()
		ids[entry["id"]] = true
	assert_bool(ids.has("words_en_50")).is_true()
	assert_bool(ids.has("words_fr_1000")).is_true()
	assert_str(str(Achievements.find(["fr"], "words_fr_100")["title"])).is_equal("Französisch-Vokabeljäger")


func test_badge_collector_needs_every_daily_kind() -> void:
	assert_int(int(Achievements.find([], "badges_all")["need"])).is_equal(Badges.DAY_ORDER.size())


func test_progress_caps_at_need_and_moments_have_none() -> void:
	var entry := Achievements.find([], "streak_7")
	assert_array(Achievements.progress(entry, {"best_streak": 3})).is_equal([3, 7])
	assert_array(Achievements.progress(entry, {"best_streak": 12})).is_equal([7, 7])
	assert_bool(Achievements.reached(entry, {"best_streak": 7})).is_true()
	var moment := Achievements.find([], "wave_last_hp")
	assert_array(Achievements.progress(moment, {})).is_equal([0, 0])
	assert_bool(Achievements.reached(moment, {})).is_false()


func test_longest_run_counts_consecutive_days() -> void:
	assert_int(Achievements.longest_run([])).is_equal(0)
	assert_int(Achievements.longest_run([10, 3, 4, 5, 5, 12, 11])).is_equal(3)
	assert_int(Achievements.longest_run([1, 3, 5])).is_equal(1)


func test_unit_facts_take_the_best_unit_and_the_best_whole_book() -> void:
	var units := {
		"a/1": {"book": "a", "tier": 4}, "a/2": {"book": "a", "tier": 1},
		"b/1": {"book": "b", "tier": 2}, "b/2": {"book": "b", "tier": 3},
	}
	assert_dict(Achievements.unit_facts(units)).is_equal({"best_unit_tier": 4, "best_book_tier": 2})
	assert_dict(Achievements.unit_facts({})).is_equal({"best_unit_tier": 0, "best_book_tier": 0})



## Gezählt wird über alle Units; die Stufe ist die des besten Wehrgangs, nicht der Summe.
func test_term_facts_count_all_units_and_take_the_best_rampart() -> void:
	var by_unit := {
		"a/1": [{"id": "term.zz.a"}, {"id": "term.zz.b"}],
		"a/2": [{"id": "term.zz.c"}],
	}
	# term.zz.b sitzt erst in einer Richtung.
	var known := ["term:term_to_def:term.zz.a", "term:def_to_term:term.zz.a",
			"term:term_to_def:term.zz.b", "term:term_to_def:term.zz.c", "term:def_to_term:term.zz.c"]
	var facts := Achievements.term_facts(by_unit, func(id: String) -> bool: return id in known)
	assert_dict(facts).is_equal({"terms_mastered": 2, "best_rampart_tier": 4})
	assert_dict(Achievements.term_facts({}, func(_id) -> bool: return true)) \
			.is_equal({"terms_mastered": 0, "best_rampart_tier": 0})


func test_mastered_terms_are_backfilled() -> void:
	var book := _book()
	assert_array(book.check({"terms_mastered": 30, "best_rampart_tier": 4}, [])) \
			.contains_exactly_in_any_order(["terms_first", "terms_25", "rampart_tier_4"])


func test_boss_books_need_every_unit_of_a_book() -> void:
	var units := {
		"a/1": {"book": "a"}, "a/2": {"book": "a"},
		"b/1": {"book": "b"}, "b/2": {"book": "b"},
	}
	var wins := {"a/1": 5, "a/2": 1, "b/1": 7}
	assert_int(Achievements.boss_books(units, wins, 1)).is_equal(1)
	assert_int(Achievements.boss_books(units, wins, 5)).is_equal(0)
	wins["a/2"] = 5
	assert_int(Achievements.boss_books(units, wins, 5)).is_equal(1)
	assert_int(Achievements.boss_books({}, wins, 1)).is_equal(0)


## Nur Units mit unregelmäßigen Verben zählen, und dort alle; Bonus-Wörter gehören zu keiner.
func test_irregular_units_need_all_irregular_verbs() -> void:
	var lexemes := [
		{"id": "go", "book": "x", "unit": 1, "irregular": true},
		{"id": "see", "book": "x", "unit": 1, "irregular": true},
		{"id": "play", "book": "x", "unit": 1},
		{"id": "eat", "book": "x", "unit": 2, "irregular": true},
		{"id": "house", "book": "x", "unit": 3},
	]
	assert_int(Achievements.irregular_units(lexemes, {"go": true, "eat": true})).is_equal(1)
	assert_int(Achievements.irregular_units(lexemes, {"go": true, "see": true, "eat": true,
			"house": true})).is_equal(2)
	assert_int(Achievements.irregular_units(lexemes, {"play": true, "house": true})).is_equal(0)


func test_levels_come_every_ten() -> void:
	for level in range(10, 101, 10):
		assert_int(int(Achievements.find([], "level_%d" % level).get("need", 0))).is_equal(level)

func test_finished_branch_is_a_learned_leaf_beyond_the_root() -> void:
	var entries := [
		{"id": "tree.t", "kind": "tree"},
		{"id": "s.root", "kind": "skill", "tier": 1, "requires": []},
		{"id": "s.mid", "kind": "skill", "tier": 2, "requires": ["s.root"]},
		{"id": "s.end", "kind": "skill", "tier": 3, "requires": ["s.mid"]},
		{"id": "s.solo", "kind": "skill", "tier": 1, "requires": []},
	]
	assert_int(Achievements.finished_branches(entries, PackedStringArray(["s.root", "s.mid"]))).is_equal(0)
	assert_int(Achievements.finished_branches(entries, PackedStringArray(["s.solo"]))).is_equal(0)
	assert_int(Achievements.finished_branches(entries,
			PackedStringArray(["s.root", "s.mid", "s.end"]))).is_equal(1)


func test_badge_kinds_count_kinds_with_a_day() -> void:
	var tally := {"hits": {"days": 3}, "kept": {"days": 0}, "revenge": {"days": 1}}
	assert_int(Achievements.badge_kinds(tally)).is_equal(2)


func test_check_backfills_what_is_reached_and_only_once() -> void:
	var book := _book()
	var facts := {"level": 11, "words_en": 120}
	var first: Array = book.check(facts, ["en"])
	assert_array(first).contains_exactly_in_any_order(
			["level_5", "level_10", "words_en_50", "words_en_100"])
	assert_bool(book.is_unlocked("level_10")).is_true()
	assert_int(book.unlocked_at("level_10")).is_greater(0)
	assert_array(book.check(facts, ["en"])).is_empty()


func test_check_only_looks_at_the_requested_facts() -> void:
	var book := _book()
	var facts := {"level": 5, "words_en": 50}
	assert_array(book.check(facts, ["en"], ["words"])).is_equal(["words_en_50"])
	assert_array(book.check(facts, ["en"], ["level"])).is_equal(["level_5"])


func test_unlocked_facts_are_not_computed_again() -> void:
	var book := _book()
	var calls := [0]
	var chests := func() -> int:
		calls[0] += 1
		return 1000
	book.check({"chests": chests}, [], ["chests"])
	assert_int(calls[0]).is_equal(1)
	book.check({"chests": chests}, [], ["chests"])
	assert_int(calls[0]).is_equal(1)


func test_moment_unlocks_once_and_never_from_facts() -> void:
	var book := _book()
	assert_array(book.check({}, [])).not_contains(["boss_flawless"])
	assert_bool(book.unlock("boss_flawless")).is_true()
	assert_bool(book.unlock("boss_flawless")).is_false()


func test_unlocked_survive_reload() -> void:
	var book := _book()
	book.check({"level": 5}, [])
	var at: int = book.unlocked_at("level_5")
	var again := _book()
	assert_bool(again.is_unlocked("level_5")).is_true()
	assert_int(again.unlocked_at("level_5")).is_equal(at)


func test_unreadable_file_unlocks_nothing() -> void:
	DirAccess.make_dir_recursive_absolute("user://progress")
	var file := FileAccess.open("user://progress/%s_achievements.json" % PROFILE, FileAccess.WRITE)
	file.store_string("{kaputt")
	file.close()
	var book := _book()
	assert_array(book.check({"level": 20}, [])).is_empty()
	assert_bool(book.unlock("boss_flawless")).is_false()


func test_caught_fish_are_counted_and_kept() -> void:
	var book := _book()
	for i in 10:
		book.on_secret_found("fish")
	# Was nicht in SECRETS steht, zählt nicht.
	book.on_secret_found("torch")
	assert_int(book.secret_count("fish")).is_equal(10)
	assert_int(book.secret_count("torch")).is_equal(0)
	var again := _book()
	assert_int(again.secret_count("fish")).is_equal(10)
	assert_array(again.check({"fish": again.secret_count("fish")}, [])).contains(["fish_10"])



func test_mini_boss_wins_are_counted_per_kind_and_kept() -> void:
	var book := _book()
	for i in 10:
		book.on_mini_boss_won("duel", false)
	book.on_mini_boss_won("forms", false)
	# Eine unbekannte Art zählt nicht.
	book.on_mini_boss_won("dragon", true)
	assert_int(book.mini_wins("duel")).is_equal(10)
	assert_int(book.mini_wins("forms")).is_equal(1)
	assert_int(book.mini_wins("dragon")).is_equal(0)
	assert_bool(book.is_unlocked("mini_duel_flawless")).is_false()
	var again := _book()
	assert_int(again.mini_wins("duel")).is_equal(10)
	var facts := {Achievements.MINI_FACT + "duel": again.mini_wins("duel")}
	assert_array(again.check(facts, [])).contains(["mini_duel_1", "mini_duel_10"])


func test_each_unit_has_its_own_cutscene_achievement() -> void:
	var book := _book()
	assert_bool(book.cutscene_seen("zz", 1)).is_false()
	book.note_cutscene("zz", 1)
	assert_bool(book.is_unlocked(Achievements.cutscene_id("zz", 1))).is_true()
	assert_bool(book.is_unlocked(Achievements.cutscene_id("zz", 2))).is_false()
	var again := _book()
	assert_bool(again.cutscene_seen("zz", 1)).is_true()
	assert_bool(again.cutscene_seen("zz", 2)).is_false()


func test_cutscene_achievements_name_their_unit_and_have_a_picture() -> void:
	var entries := Achievements.cutscene_entries([
			{"book": "greenline", "unit": 1, "id": "plan", "title": "Verlaufen"},
			{"book": "greenline", "unit": 2, "id": "plan", "title": "Verirrt"}])
	assert_str(str(entries[0]["title"])).is_equal("Verlaufen")
	assert_str(str(entries[0]["body"])).contains("Unit 1")
	assert_str(str(entries[1]["body"])).contains("Unit 2")
	assert_str(str(entries[0]["id"])).is_not_equal(str(entries[1]["id"]))
	assert_object(Achievements.icon(entries[0])).is_not_null()


func test_a_flawless_mini_boss_win_unlocks_its_hidden_achievement() -> void:
	var book := _book()
	book.on_mini_boss_won("cloze", true)
	assert_bool(book.is_unlocked("mini_cloze_flawless")).is_true()
	assert_bool(book.is_unlocked("mini_forms_flawless")).is_false()


## Jede Art hat 1, 10 und 50 Siege und einen versteckten Erfolg ohne Fehler (ADR 0043).
func test_every_mini_boss_kind_has_its_four_achievements() -> void:
	assert_array(Achievements.mini_kinds()).is_equal(MiniBoss.KINDS)
	for kind: String in MiniBoss.KINDS:
		var steps: Array = []
		for entry: Dictionary in Achievements.FIXED:
			if entry.get("fact") == Achievements.MINI_FACT + kind:
				steps.append(int(entry["need"]))
		assert_array(steps).override_failure_message(kind).is_equal([1, 10, 50])
		var hidden := Achievements.FIXED.filter(func(entry: Dictionary) -> bool:
			return entry["id"] == Achievements.mini_flawless_id(kind))
		assert_bool(bool(hidden[0].get("hidden", false)) if hidden.size() == 1 else false) \
				.override_failure_message(kind).is_true()


## Jedes Spielzeug der Karte führt zu einem versteckten Erfolg, der es zählt.
func test_every_secret_feeds_a_hidden_achievement() -> void:
	for secret: String in Achievements.SECRETS:
		var fed: Array = Achievements.FIXED.filter(func(entry: Dictionary) -> bool:
			return entry.get("fact") == secret and bool(entry.get("hidden", false)))
		assert_array(fed).override_failure_message("%s ohne versteckten Erfolg" % secret).is_not_empty()

# --- Moment-Erfolge -----------------------------------------------------------

## Das Ergebnis einer gewonnenen Welle wie bei EventBus.wave_cleared.
func _cleared(hp: int, damaged := false, form := FightKinds.WAVES) -> Dictionary:
	return form.merged({"fortress_health": hp, "damaged": damaged, "correct": 5, "missed": 0})


func test_a_wave_won_on_a_thread() -> void:
	var book := _book()
	book.on_run_started(FightKinds.WAVES)
	book.on_wave_cleared("w", _cleared(Achievements.THREAD_HP + 1, true))
	assert_bool(book.is_unlocked("wave_last_hp")).is_false()
	book.on_wave_cleared("w", _cleared(Achievements.THREAD_HP, true))
	assert_bool(book.is_unlocked("wave_last_hp")).is_true()


func test_untouched_needs_waves_without_any_damage() -> void:
	var book := _book()
	book.on_run_started(FightKinds.WAVES)
	book.on_wave_cleared("1", _cleared(100))
	book.on_wave_cleared("2", _cleared(96, true))
	book.on_wave_cleared("3", _cleared(96))
	assert_bool(book.is_unlocked("run_untouched")).is_false()
	book.on_run_started(FightKinds.WAVES)
	for wave in Achievements.UNTOUCHED_WAVES:
		book.on_wave_cleared(str(wave), _cleared(100))
	assert_bool(book.is_unlocked("run_untouched")).is_true()


## Beide gelten nur beim Tippen (ADR 0040): Karten wählen zählt nicht, auch ohne Schaden.
func test_choosing_cards_earns_neither_wave_moment() -> void:
	var book := _book()
	book.on_run_started(FightKinds.RAMPART)
	for wave in Achievements.UNTOUCHED_WAVES + 1:
		book.on_wave_cleared(str(wave), _cleared(100, false, FightKinds.RAMPART))
	book.on_wave_cleared("last", _cleared(Achievements.THREAD_HP, true, FightKinds.RAMPART))
	assert_bool(book.is_unlocked("run_untouched")).is_false()
	assert_bool(book.is_unlocked("wave_last_hp")).is_false()


func test_flawless_boss_needs_judged_answers_and_no_miss() -> void:
	var book := _book()
	book.on_boss_started("b")
	book.on_boss_won("b", "u")
	assert_bool(book.is_unlocked("boss_flawless")).is_false()
	book.on_boss_started("b")
	book.on_boss_answer("s1", "x", {"hit": true})
	book.on_boss_answer("s2", "y", {"hit": false})
	book.on_boss_won("b", "u")
	assert_bool(book.is_unlocked("boss_flawless")).is_false()
	book.on_boss_started("b")
	book.on_boss_answer("s1", "x", {"hit": true})
	book.on_boss_won("b", "u")
	assert_bool(book.is_unlocked("boss_flawless")).is_true()


# --- Einblendung --------------------------------------------------------------

func test_toast_shows_queued_achievements_in_turn() -> void:
	var toast: CanvasLayer = auto_free(TOAST.instantiate())
	add_child(toast)
	var seen: Array = []
	toast.shown.connect(func(id: String) -> void: seen.append(id))
	toast.announce("level_5")
	toast.announce("streak_7")
	assert_bool(toast.is_busy()).is_true()
	await await_millis(100)
	assert_bool((toast.get_node("%Card") as Control).visible).is_true()
	assert_str((toast.get_node("%Title") as Label).text).is_equal("Level 5")
	await await_millis(int(1000 * 2 * (toast.SHOW_S + toast.SLIDE_S + toast.FADE_S)) + 300)
	assert_array(seen).is_equal(["level_5", "streak_7"])
	assert_bool(toast.is_busy()).is_false()
	assert_bool((toast.get_node("%Card") as Control).visible).is_false()
	remove_child(toast)


func test_a_long_queue_runs_faster() -> void:
	var toast: CanvasLayer = auto_free(TOAST.instantiate())
	add_child(toast)
	var seen: Array = []
	toast.shown.connect(func(id: String) -> void: seen.append(id))
	for id in ["level_5", "level_10", "level_20"]:
		toast.announce(id)
	await await_millis(int(1000 * 3 * (toast.FAST_S + toast.SLIDE_S + toast.FADE_S)) + 400)
	assert_array(seen).is_equal(["level_5", "level_10", "level_20"])
	remove_child(toast)


func test_warm_up_card_stays_under_the_veil() -> void:
	var toast: CanvasLayer = auto_free(TOAST.instantiate())
	add_child(toast)
	var veil: CanvasLayer = auto_free(preload("res://scenes/ui/scene_zoom.tscn").instantiate())
	var top := toast.layer
	toast.warm_up("Ab1")
	assert_int(toast.layer).is_less(veil.layer)
	toast.cool_down()
	assert_int(toast.layer).is_equal(top)
	remove_child(toast)


# --- Ansicht ------------------------------------------------------------------

func test_every_achievement_has_a_picture() -> void:
	for entry: Dictionary in Achievements.catalog(["en"]):
		assert_object(Achievements.icon(entry)).override_failure_message(str(entry["id"])).is_not_null()
	assert_object(Achievements.icon(Achievements.HIDDEN_ICON)).is_not_null()


func test_a_locked_row_is_grey_with_progress_and_an_unlocked_one_has_a_stamp() -> void:
	var row: AchievementRow = auto_free(ROW.instantiate())
	add_child(row)
	var entry := Achievements.find(["en"], "words_en_500")
	row.setup(entry, 0, [170, 500])
	assert_object((row.get_node("%Icon") as CanvasItem).material).is_not_null()
	assert_bool((row.get_node("%Progress") as Control).visible).is_true()
	assert_str((row.get_node("%Count") as Label).text).is_equal("170 / 500")
	row.setup(entry, 1_700_000_000, [500, 500])
	assert_object((row.get_node("%Icon") as CanvasItem).material).is_null()
	assert_bool((row.get_node("%Progress") as Control).visible).is_false()
	assert_str((row.get_node("%State") as Label).text).starts_with("Freigeschaltet")
	remove_child(row)
