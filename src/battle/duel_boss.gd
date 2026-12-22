class_name DuelBoss
## Regeln des Duell-Mini-Bosses (ADR 0042): welche Aufgaben er stellt, welche Karten daneben
## liegen und wie lange Zeit bleibt. Das Bild ist DuelStage, gebucht wird im Wellenkampf.

const KIND := "duel"
## So viele Aufgaben braucht jede Phase mindestens, sonst kommt kein Duell.
const MIN_TASKS := 2
## Anteil des Lernzuwachses einer richtig gewählten Karte (PlayerProgress.record).
const PICK_GAIN := 0.5
## Antwortzeit (s) bei REFERENCE_SPEED: Karte wählen, Antwort tippen.
const BASE_PICK := 6.0
const BASE_TYPE := 9.0
## Höchstens so viele Karten.
const CARDS := 4


## Die Aufgaben des Duells aus der Auflistung (WaveGenerator.listing), als Indizes:
## { pick: Formaufgaben, sonst Übersetzungen aus dem Deutschen; type: Übersetzungen aus dem
## Deutschen }, {} wenn eine Phase weniger als MIN_TASKS hätte. Aufgaben, deren Lösung sonst
## auf dem Schild stünde (`help`, noch nicht eingeführt), kommen nur, wenn es ohne sie nicht
## reicht, und dann hinter den anderen.
static func tasks(listing: Array) -> Dictionary:
	var forms: Array = []
	var typed: Array = []
	for helped in [false, true]:
		for i in listing.size():
			var c: Dictionary = listing[i]
			if bool(c.get("help", false)) != helped:
				continue
			if is_form(c):
				forms.append(i)
			elif is_attack(c):
				typed.append(i)
		var pick := forms if forms.size() >= MIN_TASKS else typed
		if pick.size() >= MIN_TASKS and typed.size() >= MIN_TASKS:
			return {"pick": pick, "type": typed}
	return {}


static func is_form(candidate: Dictionary) -> bool:
	return not str(candidate["definition"].get("requires_form", "")).is_empty()


## Eine Übersetzung aus dem Deutschen: getippt wird das fremde Wort.
static func is_attack(candidate: Dictionary) -> bool:
	var definition: Dictionary = candidate["definition"]
	return str(definition.get("task_type", "")) == "translate" \
			and str(definition.get("direction", "")).begins_with("de_to_")


## Die nächste Aufgabe aus `indices`: die am seltensten gestellte (`asked`: Index -> Anzahl),
## bei Gleichstand die vordere, nie `last` zweimal hintereinander, wenn es eine andere gibt.
## -1 ohne Aufgaben.
static func next_task(indices: Array, asked: Dictionary, last: int) -> int:
	var best := -1
	for i in indices:
		if int(i) == last and indices.size() > 1:
			continue
		if best < 0 or int(asked.get(int(i), 0)) < int(asked.get(best, 0)):
			best = int(i)
	return best


## Die Karten einer Abwehr: die Lösung `answer` und bis zu CARDS - 1 falsche, zuerst aus
## `near` (Formen desselben Worts), dann aus `far` (andere Wörter). Was `accepted` trifft
## (AnswerEvaluator), doppelt ist oder leer, fällt weg. Gemischt mit `rng`:
## { options: [String], answer: Index }, {} ohne eine einzige falsche Karte.
static func options(answer: String, accepted: Array, near: Array, far: Array,
		evaluator: AnswerEvaluator, rng: RandomNumberGenerator) -> Dictionary:
	var wrong: Array = []
	var seen := {answer.to_lower(): true}
	for pool in [near, far]:
		var shuffled: Array = pool.duplicate()
		_shuffle(shuffled, rng)
		for value in shuffled:
			var text := str(value).strip_edges()
			if wrong.size() >= CARDS - 1:
				break
			if text.is_empty() or seen.has(text.to_lower()):
				continue
			seen[text.to_lower()] = true
			if evaluator.evaluate_answers(accepted, text):
				continue
			wrong.append(text)
	if wrong.is_empty():
		return {}
	var cards: Array = [answer] + wrong
	_shuffle(cards, rng)
	return {"options": cards, "answer": cards.find(answer)}


## Antwortzeit (s) einer Aufgabe mit dem Tempo `speed` (WaveGenerator._build_plan): wo ein
## Monster langsamer läuft, bleibt mehr Zeit.
static func window(base: float, speed: float) -> float:
	return base * WaveGenerator.REFERENCE_SPEED / maxf(speed, 0.1)


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
