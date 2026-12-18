extends GdUnitTestSuite
## WaveGenerator.nothing_due: rät der Wellenabschluss zum Rasten? Nur, wenn im Pool keine
## Aufgabe mehr neu oder fällig ist. Der Lernstand ist erfunden (wie PlayerProgress.state_of).

const NO_MATCH_TAG := "kein-tag-mit-diesem-namen"
const NOW := 1_000_000
## Ein Tag vor bzw. nach `NOW`.
const DAY := 86400


func _rested(_id: String) -> Dictionary:
	return {"last_seen": NOW - DAY, "due_at": NOW + DAY, "confidence": 0.5}


func test_new_tasks_are_not_done(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	var generator := WaveGenerator.new()
	assert_bool(generator.nothing_due({}, func(_id: String) -> Dictionary: return {}, NOW)) \
			.is_false()


func test_a_pool_resting_everywhere_is_done(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	assert_bool(WaveGenerator.new().nothing_due({}, _rested, NOW)).is_true()


func test_one_due_task_keeps_the_pool_open(
		do_skip := LanguageData.missing(), skip_reason := LanguageData.REASON) -> void:
	var generator := WaveGenerator.new()
	var due_id := ""
	for c in generator.candidates({}):
		if not generator.plan(c).is_empty():
			due_id = str(c["learnable_id"])
			break
	var state := func(id: String) -> Dictionary:
		if id == due_id:
			return {"last_seen": NOW - 2 * DAY, "due_at": NOW - DAY, "confidence": 0.5}
		return _rested(id)
	assert_bool(generator.nothing_due({}, state, NOW)).is_false()


func test_an_empty_pool_is_never_done() -> void:
	assert_bool(WaveGenerator.new().nothing_due({"tags": [NO_MATCH_TAG]}, _rested, NOW)) \
			.is_false()


## Der Wehrgang prüft seinen Fragenpool nach derselben Regel.
func test_the_rampart_pool_is_done_when_every_question_rests() -> void:
	var pool := [{"learnable_id": "term:term_to_def:term.zz.a"},
			{"learnable_id": "term:def_to_term:term.zz.a"}]
	assert_bool(RampartForm.nothing_due(pool, _rested, NOW)).is_true()
	var one_new := func(id: String) -> Dictionary:
		return {} if id.begins_with("term:def_to_term") else _rested(id)
	assert_bool(RampartForm.nothing_due(pool, one_new, NOW)).is_false()
	assert_bool(RampartForm.nothing_due([], _rested, NOW)).is_false()
