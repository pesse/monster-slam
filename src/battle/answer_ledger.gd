class_name AnswerLedger
extends RefCounted
## Bucht die Antworten jeder Kampfform (ADR 0040, Nachtrag): Lernstand, Meisterung und
## Plaketten, samt Signalen und Feier. Das Gerüst legt es an, die Form bucht nur darüber.
## Je Antwort `book`, dann (nach ihrer eigenen Spurzeile) `report_mastery` und, wo es
## Plaketten gibt, `report_badges`.

## Zeigt Feiern und Plaketten; der Baum steht so lange (Fight).
var celebration: MasteryCelebration
var badges := Badges.new()


func _init(shown_by: MasteryCelebration) -> void:
	celebration = shown_by


## Bucht eine Antwort in den Lernstand, Argumente wie PlayerProgress.record. Zurück kommt der
## Beleg für `report_mastery` und `report_badges`.
func book(task_id: String, correct: bool, response_time_ms := 0, initial_confidence := -1.0,
		gain_factor := 1.0) -> Dictionary:
	# Vor record(): das überschreibt, woran Revanche und Co. hängen.
	var receipt := badges.before_hit(task_id)
	var lapsed := PlayerProgress.has_seen(task_id) and not PlayerProgress.is_mastered(task_id)
	receipt["newly_mastered"] = PlayerProgress.record(task_id, correct, response_time_ms,
			initial_confidence, -1, gain_factor)
	receipt["regained"] = lapsed and not bool(receipt["newly_mastered"]) \
			and PlayerProgress.is_mastered(task_id)
	EventBus.item_reviewed.emit(task_id, correct, response_time_ms)
	return receipt


## Meldet, was die Antwort über die Schwelle gebracht hat, zum ersten Mal oder nach einem
## Rückfall: die Aufgabe und, wenn es damit sitzt, das Wort oder den Fachbegriff. true, wenn
## es etwas gab.
func report_mastery(receipt: Dictionary) -> bool:
	var task_id := str(receipt["task"])
	if bool(receipt["newly_mastered"]):
		EventBus.task_mastered.emit(task_id)
	elif bool(receipt["regained"]):
		EventBus.task_regained.emit(task_id)
	else:
		return false
	var lexeme_id := PlayerProgress.mastered_lexeme_of(task_id)
	if not lexeme_id.is_empty():
		EventBus.lexeme_mastered.emit(lexeme_id)
	if task_id.get_slice(":", 0) == TermQuiz.TASK_TYPE:
		var term := ContentRegistry.term(task_id.get_slice(":", 2))
		if not term.is_empty() \
				and int(TermQuiz.counts([term], PlayerProgress.is_mastered)["done"]) == 1:
			EventBus.term_mastered.emit(str(term["id"]))
	return true


## Die Plaketten eines Treffers. Nach `report_mastery`: deren Feier geht vor.
func report_badges(receipt: Dictionary) -> void:
	_announce(badges.after_hit(receipt))
	if badges.revenges_this_wave >= Achievements.REVENGES:
		AchievementBook.unlock("revenge_3")


## Die Plaketten einer gewonnenen Welle, Argumente wie Badges.wave_won. true, wenn es welche
## gab; dann endet die Welle erst nach ihrer Feier.
func wave_won(low_ratio: float, last_left := INF) -> bool:
	return _announce(badges.wave_won(low_ratio, last_left))


## Lässt mit `celebration.hold` zurückgehaltene Feiern laufen und wartet, bis alle vorbei
## sind; ohne Feier kehrt es sofort zurück.
func settle() -> void:
	celebration.release()
	while celebration.is_busy():
		await celebration.finished


func _announce(earned: Array) -> bool:
	for badge: Dictionary in earned:
		EventBus.badge_earned.emit(str(badge["id"]), int(badge["tier"]))
		celebration.announce(badge)
	return not earned.is_empty()
