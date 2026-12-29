extends GdUnitTestSuite
## Ereignis-Protokoll: Zeilenformat, die Falscheingabe, Vorher/Nachher, Rollen, Schalter.
##
## Geprüft wird auf einer EIGENEN TraceLog-Instanz mit eigenem Profil, nicht am Autoload:
## dessen Datei ist die echte Spur des Spielers, und user:// ist projektübergreifend
## dasselbe Verzeichnis. Die Instanz liegt nicht im Szenenbaum, also läuft kein _ready()
## und nichts hängt am EventBus — die öffentlichen note_* sind genau deshalb öffentlich.
##
## GameState ist Autoload und geteilter Zustand (die Wellen-Zeilen lesen HP und Rüstung
## dort) -> vorher und nachher reset().

const TRACE_LOG := preload("res://src/learning/trace_log.gd")
const TEST_PROFILE := "zz-trace-test"
const OTHER_PROFILE := "zz-trace-test-other"

## Eine aufgelöste Aufgabe, wie sie der TaskResolver liefert — erfunden, damit der Test
## nicht am Submodule hängt.
const TASK := {
	"learnable_id": "translate:de_to_en:zz.lex.coral",
	"source_id": "zz.lex.coral",
	"task_type": "translate",
	"direction": "de_to_en",
	"prompt": "Koralle",
	"accepted_answers": ["coral"],
	"difficulty": 2,
	"initial_confidence": 0.3,
}

var _log: Node


func before_test() -> void:
	GameState.reset()
	_log = auto_free(TRACE_LOG.new())
	_log.player_id = TEST_PROFILE
	_remove_files()


func after_test() -> void:
	_log._close()
	GameState.reset()
	_remove_files()


func _remove_files() -> void:
	for profile in [TEST_PROFILE, OTHER_PROFILE]:
		DirAccess.remove_absolute("user://logs/%s_trace.jsonl" % profile)
		DirAccess.remove_absolute("user://logs/%s_trace.1.jsonl" % profile)


## Die geschriebenen Zeilen als Dictionaries. Scheitert das Parsen, ist die Datei keine
## JSON-Lines-Datei mehr — und genau das soll auffallen.
func _lines(path := "") -> Array:
	var p: String = path if not path.is_empty() else _log.path()
	if not FileAccess.file_exists(p):
		return []
	var out: Array = []
	for raw in FileAccess.get_file_as_string(p).split("\n", false):
		var parsed: Variant = JSON.parse_string(raw)
		assert_that(parsed).append_failure_message("keine gültige JSON-Zeile: %s" % raw).is_not_null()
		out.append(parsed)
	return out


## Meisterungen (Issue #23) sind eigene Zeilen, nur mit Ids.
func test_masteries_are_logged() -> void:
	_log.note_task_mastered(TASK["learnable_id"])
	_log.note_lexeme_mastered(TASK["source_id"])
	_log.note_term_mastered("term.zz.a")
	_log.note_task_regained(TASK["learnable_id"])
	var lines := _lines()
	assert_array(lines.map(func(l): return l["e"])) \
			.is_equal(["mastered", "word_mastered", "term_mastered", "regained"])
	assert_str(str(lines[3]["id"])).is_equal(TASK["learnable_id"])
	assert_str(str(lines[2]["id"])).is_equal("term.zz.a")
	assert_str(str(lines[0]["id"])).is_equal(TASK["learnable_id"])
	assert_str(str(lines[1]["lex"])).is_equal(TASK["source_id"])


## Das Wachkatapult schreibt eine eigene Zeile: keine Antwort, aber welche Aufgabe und mit
## welcher Confidence.
func test_a_catapult_shot_is_logged() -> void:
	_log.note_catapult(TASK)
	var lines := _lines()
	assert_int(lines.size()).is_equal(1)
	assert_str(str(lines[0]["e"])).is_equal("catapult")
	assert_str(str(lines[0]["id"])).is_equal(TASK["learnable_id"])
	assert_str(str(lines[0]["lex"])).is_equal(TASK["source_id"])
	assert_str(str(lines[0]["prompt"])).is_equal(TASK["prompt"])
	assert_bool(lines[0].has("conf")).is_true()


## „Schnell auflösen" steht als eigene Zeile vor den Leaks, die es auslöst.
func test_a_fast_resolve_is_logged_with_its_wave() -> void:
	GameState.current_wave = "procedural_3"
	_log.note_fast_resolve(4, 2)
	_log.note_leak(TASK, 10)
	var lines := _lines()
	assert_array(lines.map(func(l): return l["e"])).is_equal(["fast_resolve", "leak"])
	assert_str(str(lines[0]["wave"])).is_equal("procedural_3")
	assert_int(int(lines[0]["unspawned"])).is_equal(4)
	assert_int(int(lines[0]["on_field"])).is_equal(2)


func _verdict(matched: bool, id: String, candidates: Array) -> Dictionary:
	return {
		"matched": matched, "complete": matched, "learnable_id": id, "source_id": "",
		"response_time_ms": 1200 if matched else 0, "canonical": "", "candidates": candidates,
	}


# --- Zeilenformat -------------------------------------------------------------

## `exact` steht nur in der Zeile, wenn die Schreibweise nachgesehen wurde (ADR 0008).
func test_a_lenient_hit_writes_exact_false() -> void:
	var verdict := _verdict(true, TASK["learnable_id"], [TASK["learnable_id"]])
	_log.note_answer("coral", verdict)
	verdict["exact"] = false
	verdict["canonical"] = "córal"
	_log.note_answer("coral", verdict)
	var lines := _lines()
	assert_bool(lines[0].has("exact")).is_false()
	assert_bool(lines[1]["exact"]).is_false()
	assert_str(str(lines[1]["canonical"])).is_equal("córal")


## `hint` steht nur, wenn der erste Buchstabe auf dem Schild stand (Flüstermuschel).
func test_a_hit_with_the_first_letter_writes_hint() -> void:
	var verdict := _verdict(true, TASK["learnable_id"], [TASK["learnable_id"]])
	_log.note_answer("coral", verdict)
	verdict["hint"] = true
	_log.note_answer("coral", verdict)
	var lines := _lines()
	assert_bool(lines[0].has("hint")).is_false()
	assert_bool(lines[1]["hint"]).is_true()

func test_every_event_becomes_one_line() -> void:
	_log.note_run_start()
	_log.note_wave_start("procedural_1")
	_log.note_spawn(TASK)
	_log.note_answer("coral", _verdict(true, TASK["learnable_id"], [TASK["learnable_id"]]))
	_log.note_wave_clear("procedural_1")
	_log.note_run_end({"wave_reached": 2, "difficulty_last": 3, "last_wave_won": true})
	var kinds: Array = []
	for line in _lines():
		kinds.append(line["e"])
	assert_array(kinds).is_equal(
			["run_start", "wave_start", "spawn", "answer", "wave_clear", "run_end"])


## Lauf- und Wellensignale sind für alle Kampfformen gleich (ADR 0040); die Zeilen des
## Wellenkampfs bleiben, wie sie waren.
func _kinds_of_lines() -> Array:
	var kinds: Array = []
	for line in _lines():
		kinds.append(line["e"])
	return kinds


func test_the_wave_fight_keeps_its_lines() -> void:
	_log.note_run_started(FightKinds.WAVES)
	_log.note_wave_started("procedural_1")
	_log.note_wave_cleared("procedural_1", FightKinds.WAVES.merged({"fortress_health": 80}))
	_log.note_wave_started("procedural_2")
	GameState.fortress_health = 0
	_log.note_run_ended(FightKinds.WAVES.merged({"wave_reached": 2, "last_wave_won": false}))
	assert_array(_kinds_of_lines()).is_equal(
			["run_start", "wave_start", "wave_clear", "wave_start", "run_end"])


## Der Wehrgang schreibt seine Zeilen wie zuvor: auch die verlorene Welle, aber keine
## Zeile für den Wellenbeginn.
func test_the_rampart_keeps_its_lines_and_the_lost_wave() -> void:
	_log.note_run_started(FightKinds.RAMPART)
	_log.note_wave_started("rampart_1")
	GameState.wave_number = 1
	_log.note_wave_cleared("rampart_1", FightKinds.RAMPART.merged({"fortress_health": 80}))
	_log.note_wave_started("rampart_2")
	GameState.wave_number = 2
	GameState.fortress_health = 0
	_log.note_run_ended(FightKinds.RAMPART.merged({"wave_reached": 2, "last_wave_won": false}))
	var lines := _lines()
	assert_array(_kinds_of_lines()).is_equal(
			["rampart_start", "rampart_wave", "rampart_wave", "rampart_end"])
	assert_array([int(lines[1]["wave"]), lines[1]["won"]]).is_equal([1, true])
	assert_array([int(lines[2]["wave"]), lines[2]["won"]]).is_equal([2, false])
	assert_array([int(lines[3]["wave_reached"]), lines[3]["won"]]).is_equal([2, false])


## Zur Auswertung der falschen Karten steht in der Antwortzeile, was zu sehen war und was
## gewählt wurde; hinaus geht davon nichts (TraceSanitizer.KEEP).
func test_the_rampart_answer_keeps_the_cards_it_showed() -> void:
	var question := {"prompt": "Systemtest", "options": ["a.", "b.", "c.", "d."], "answer": 2}
	_log.note_rampart_answer("term:term_to_def:term.zz.systemtest", false, question, 1)
	var line: Dictionary = _lines()[0]
	assert_str(str(line["prompt"])).is_equal("Systemtest")
	assert_array(line["cards"]).is_equal(["a.", "b.", "c.", "d."])
	assert_array([int(line["pick"]), int(line["right"])]).is_equal([1, 2])
	assert_bool(line["hit"]).is_false()
	assert_array(TraceSanitizer.KEEP["rampart_answer"]).not_contains(["prompt", "cards"])


## Ein Abbruch mitten in der Welle schreibt keine Wellenzeile.
func test_an_aborted_rampart_writes_no_wave_line() -> void:
	_log.note_run_started(FightKinds.RAMPART)
	_log.note_wave_started("rampart_1")
	_log.note_run_ended(FightKinds.RAMPART.merged({"wave_reached": 1, "last_wave_won": false}))
	assert_array(_kinds_of_lines()).is_equal(["rampart_start", "rampart_end"])


## Die dokumentierten Schlüssel der spawn-Zeile — ohne sie ist die Spur nicht auswertbar.
func test_the_spawn_line_carries_the_lexeme() -> void:
	_log.note_spawn(TASK)
	var line: Dictionary = _lines()[0]
	for key in ["at", "ms", "e", "id", "lex", "type", "dir", "prompt", "answers", "conf", "diff"]:
		assert_bool(line.has(key)).append_failure_message("spawn-Zeile ohne '%s'" % key).is_true()
	assert_str(line["id"]).is_equal(TASK["learnable_id"])
	assert_str(line["lex"]).is_equal("zz.lex.coral")
	assert_str(line["prompt"]).is_equal("Koralle")
	assert_array(line["answers"]).is_equal(["coral"])



## Der Grund der Wahl (WaveGenerator.pick_reason) steht in jeder spawn-Zeile.
func test_the_spawn_line_carries_why_it_was_picked() -> void:
	var task: Dictionary = TASK.duplicate()
	task["pick"] = {"group": "due", "repeat": false, "pos": 0, "pool": 3}
	_log.note_spawn(task)
	var line: Dictionary = _lines()[0]
	assert_str(str(line["why"]["group"])).is_equal("due")
	assert_int(int(line["why"]["pool"])).is_equal(3)


## Der Grund, aus dem es das Protokoll gibt: eine Eingabe, die auf kein Monster passte,
## wurde vorher restlos verworfen. Sie steht jetzt da — mit leerer id und dem, was auf dem
## Feld stand, als sie abgewiesen wurde.
func test_a_rejected_answer_is_logged_with_the_field() -> void:
	_log.note_answer("korall", _verdict(false, "", [TASK["learnable_id"]]))
	var line: Dictionary = _lines()[0]
	assert_str(line["e"]).is_equal("answer")
	assert_str(line["text"]).is_equal("korall")
	assert_bool(line["hit"]).is_false()
	assert_str(line["id"]).is_equal("")
	assert_array(line["field"]).is_equal([TASK["learnable_id"]])


func test_a_leaked_monster_names_its_word() -> void:
	_log.note_leak(TASK, 10)
	var line: Dictionary = _lines()[0]
	assert_str(line["e"]).is_equal("leak")
	assert_str(line["id"]).is_equal(TASK["learnable_id"])
	assert_str(line["prompt"]).is_equal("Koralle")
	# JSON kennt nur Zahlen: was als 10 in der Datei steht, kommt als 10.0 zurück.
	assert_int(int(line["dmg"])).is_equal(10)


## Vorher/Nachher steht in ZWEI Zeilen und nicht in einem mitgeführten Feld: die
## spawn-Zeile trägt die Confidence vor der Antwort, die answer-Zeile die danach.
func test_the_confidence_comes_from_the_progress_and_changes_between_the_lines() -> void:
	var progress: Node = auto_free(preload("res://src/learning/player_progress.gd").new())
	progress.player_id = TEST_PROFILE
	_log.progress = progress
	_log.note_spawn(TASK)
	progress.record(TASK["learnable_id"], true, 900, 0.3)
	_log.note_answer("coral", _verdict(true, TASK["learnable_id"], []))
	var lines: Array = _lines()
	assert_float(lines[0]["conf"]).is_less(float(lines[1]["conf"]))


## Ohne PlayerProgress (Test, Werkbank) fällt die Confidence auf den mitgelieferten Prior
## zurück, statt die Zeile scheitern zu lassen.
func test_without_a_progress_the_prior_stands_in() -> void:
	_log.note_spawn(TASK)
	assert_float(_lines()[0]["conf"]).is_equal_approx(0.3, 0.001)


# --- Rollen, Schalter, Profil -------------------------------------------------

func test_the_file_rolls_into_a_second_generation() -> void:
	_log.max_bytes = 400
	for i in 20:
		_log.note_leak(TASK, i)
	assert_bool(FileAccess.file_exists(_log.previous_path())) \
			.append_failure_message("keine vorige Generation angelegt").is_true()
	assert_bool(FileAccess.file_exists(_log.path())).is_true()
	# Die vorige Generation ist voll, die neue fängt wieder klein an.
	assert_int(_lines(_log.path()).size()).is_less(_lines(_log.previous_path()).size())


## Genau zwei Generationen: die dritte Runde überschreibt die vorige, sie legt keine an.
func test_only_two_generations_survive() -> void:
	_log.max_bytes = 200
	for i in 60:
		_log.note_leak(TASK, i)
	assert_bool(FileAccess.file_exists("user://logs/%s_trace.2.jsonl" % TEST_PROFILE)).is_false()


func test_a_switched_off_log_writes_nothing() -> void:
	_log.set_enabled(false)
	_log.note_run_start()
	_log.note_spawn(TASK)
	assert_bool(FileAccess.file_exists(_log.path())) \
			.append_failure_message("abgeschaltet und trotzdem geschrieben").is_false()


func test_switching_the_profile_starts_a_new_file() -> void:
	_log.note_run_start()
	_log.switch_to(OTHER_PROFILE)
	_log.note_run_start()
	assert_str(_log.path()).contains(OTHER_PROFILE)
	assert_int(_lines("user://logs/%s_trace.jsonl" % TEST_PROFILE).size()).is_equal(1)
	assert_int(_lines("user://logs/%s_trace.jsonl" % OTHER_PROFILE).size()).is_equal(1)


func test_clear_removes_both_generations() -> void:
	_log.max_bytes = 300
	for i in 20:
		_log.note_leak(TASK, i)
	_log.clear()
	assert_bool(FileAccess.file_exists(_log.path())).is_false()
	assert_bool(FileAccess.file_exists(_log.previous_path())).is_false()
	assert_int(_log.size_bytes()).is_equal(0)


## Nach dem Leeren schreibt der nächste Eintrag wieder — eine geleerte Spur ist kein
## abgeschaltetes Protokoll.
func test_writing_continues_after_clear() -> void:
	_log.note_run_start()
	_log.clear()
	_log.note_run_start()
	assert_int(_lines().size()).is_equal(1)


# --- Lesen für die Ansicht ----------------------------------------------------

## recent() liefert die letzten Zeilen, älteste zuerst, und schneidet vorne ab.
func test_recent_returns_the_last_lines_oldest_first() -> void:
	for i in 5:
		_log.note_wave_start("procedural_%d" % i)
	var lines: Array = _log.recent(3)
	assert_array(lines.map(func(l): return l["wave"])) \
			.is_equal(["procedural_2", "procedural_3", "procedural_4"])


## Reicht die laufende Generation nicht, kommt das Ende der vorigen davor — gleich nach
## dem Rollen wäre die Ansicht sonst leer.
func test_recent_reaches_into_the_previous_generation() -> void:
	_log.max_bytes = 400
	for i in 8:
		_log.note_wave_start("procedural_%d" % i)
	assert_bool(FileAccess.file_exists(_log.previous_path())).is_true()
	var waves: Array = _log.recent(100).map(func(l): return l["wave"])
	assert_str(str(waves.back())).is_equal("procedural_7")
	assert_str(str(waves.front())).is_equal("procedural_0")


## Gelesen wird nur das Dateiende. Die angeschnittene erste Zeile fällt weg, auch wenn der
## Schnitt mitten in einem Umlaut liegt, und keine Zeile kommt kaputt heraus.
func test_recent_reads_only_the_tail_and_drops_the_cut_line() -> void:
	for i in 20:
		_log.note_answer("Übung-%d" % i, _verdict(false, "", []))
	var lines: Array = _log.recent(100, 300)
	assert_bool(lines.is_empty()).is_false()
	assert_int(lines.size()).is_less(20)
	assert_str(str(lines.back()["text"])).is_equal("Übung-19")
	for line in lines:
		assert_str(str(line["text"])).starts_with("Übung-")


# --- Die Nahtstellen am EventBus ----------------------------------------------

## Das Protokoll hängt nur am EventBus. Ändert jemand dort eine Signatur, hört es still
## auf zu schreiben — der Handler wird nie gerufen, und nichts wird rot. Deshalb steht die
## Signatur hier als Behauptung.
func test_the_event_bus_carries_the_arguments_the_log_needs() -> void:
	var expected := {
		"monster_spawned": ["monster", "task"],
		"monster_reached_fortress": ["monster", "task", "damage"],
		"answer_judged": ["text", "verdict"],
		"run_started": ["form"],
		"run_ended": ["summary"],
		"wave_started": ["wave_id"],
		"wave_cleared": ["wave_id", "result"],
		"rampart_answered": ["learnable_id", "correct", "question", "chosen"],
	}
	var found := {}
	for entry in EventBus.get_signal_list():
		var sig_name := str(entry["name"])
		if not expected.has(sig_name):
			continue
		var names: Array = []
		for arg in entry["args"]:
			names.append(str(arg["name"]))
		found[sig_name] = names
	assert_dict(found).is_equal(expected)
