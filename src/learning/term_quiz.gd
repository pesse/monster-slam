class_name TermQuiz
extends RefCounted
## Die Fragen des Wehrgangs (ADR 0035): zwei Richtungen je Fachbegriff, dazu Fallbeispiel →
## Begriff, wo der Begriff `scenarios` trägt; vier Karten mit einer richtigen, und welche
## Fragen eine Welle stellt. Reine Rechnung ohne Zustand; die
## Begriffe kommen aus ContentRegistry.terms_of.

const TASK_TYPE := "term"
## Begriff am Monster, Definitionen zur Wahl.
const TERM_TO_DEF := "term_to_def"
## Definition am Monster, Begriffe zur Wahl.
const DEF_TO_TERM := "def_to_term"
## Fallbeispiel am Monster (eines aus `scenarios`), Begriffe zur Wahl.
const SCENARIO_TO_TERM := "scenario_to_term"
## Die Richtungen, die jeder Begriff hat.
const DIRECTIONS := [TERM_TO_DEF, DEF_TO_TERM]
## Was in der Statistik an der Stelle der langen Texte steht.
const DEFINITION_WORD := "Beschreibung"
const SCENARIO_WORD := "Situation"
## Grundschwierigkeit je Richtung auf der Skala der task_definitions (1..DIFFICULTY_MAX):
## einen Begriff aus der Definition zu nennen ist schwerer, als die Definition zu erkennen;
## ihn in einer Situation wiederzuerkennen, am schwersten.
const DIFFICULTY := {TERM_TO_DEF: 2, DEF_TO_TERM: 3, SCENARIO_TO_TERM: 4}
## Karten je Frage.
const CHOICES := 4


static func learnable_id(direction: String, term_id: String) -> String:
	return "%s:%s:%s" % [TASK_TYPE, direction, term_id]


## Eine Aufgabe als Text: „Regressionstest → Beschreibung“, „Situation → Regressionstest“;
## "" für eine unbekannte Richtung.
static func task_label(direction: String, term_name: String) -> String:
	match direction:
		TERM_TO_DEF:
			return "%s → %s" % [term_name, DEFINITION_WORD]
		DEF_TO_TERM:
			return "%s → %s" % [DEFINITION_WORD, term_name]
		SCENARIO_TO_TERM:
			return "%s → %s" % [SCENARIO_WORD, term_name]
	return ""


## Das Lernziel eines Begriffs (ContentRegistry.terms_of) mit Stufe, Überschrift und Quelle:
## „Lernziel FL-4.2.2 (K3) · Grenzwertanalyse · CTFL-Lehrplan 4.0.2“; "" ohne Lernziel.
## Die Nummer ist der Teil der Id nach dem Doppelpunkt.
static func objective_line(term: Dictionary) -> String:
	var objective: Dictionary = term.get("objective_entry", {})
	if objective.is_empty():
		return ""
	var head := "Lernziel " + str(objective.get("id", "")).get_slice(":", 1)
	var level := str(objective.get("level", ""))
	if not level.is_empty():
		head += " (%s)" % level
	var source: Dictionary = term.get("source", {})
	var origin := ("%s %s" % [source.get("title", ""), source.get("version", "")]).strip_edges()
	return " · ".join([head, str(objective.get("title", "")), origin].filter(
			func(part: String) -> bool: return not part.is_empty()))


## Die Begriffe der Themen `topics` (Ids); leer heißt alle.
static func of_topics(terms: Array, topics: Array) -> Array:
	if topics.is_empty():
		return terms
	return terms.filter(func(t: Dictionary) -> bool: return str(t.get("topic", "")) in topics)


## Die Richtungen, in denen ein Begriff gefragt wird: DIRECTIONS, mit Fallbeispielen dazu
## SCENARIO_TO_TERM.
static func directions_of(term: Dictionary) -> Array:
	var out: Array = DIRECTIONS.duplicate()
	if not scenarios_of(term).is_empty():
		out.append(SCENARIO_TO_TERM)
	return out


## Wie viele Begriffe gemeistert sind, also in allen ihren Richtungen: { done, total }.
## `is_mastered(learnable_id) -> bool`, im Spiel PlayerProgress.is_mastered. Mit `has_seen`
## (PlayerProgress.has_seen) kommt `started` dazu: nicht gemeistert, aber schon gefragt.
static func counts(terms: Array, is_mastered: Callable, has_seen := Callable()) -> Dictionary:
	var done := 0
	var started := 0
	for term: Dictionary in terms:
		var ids := directions_of(term).map(func(d): return learnable_id(d, str(term["id"])))
		if ids.all(func(id): return bool(is_mastered.call(id))):
			done += 1
		elif has_seen.is_valid() and ids.any(func(id): return bool(has_seen.call(id))):
			started += 1
	var out := {"done": done, "total": terms.size()}
	if has_seen.is_valid():
		out["started"] = started
	return out


## Alle Fragen zu `terms`: { learnable_id, direction, term }, je Begriff eine je Richtung
## (directions_of).
static func questions(terms: Array) -> Array:
	var out: Array = []
	for term: Dictionary in terms:
		for direction in directions_of(term):
			out.append({"learnable_id": learnable_id(direction, str(term["id"])),
					"direction": direction, "term": term})
	return out


## Die nicht leeren Fallbeispiele eines Begriffs.
static func scenarios_of(term: Dictionary) -> Array:
	return Array(term.get("scenarios", [])).map(func(s): return str(s).strip_edges()) \
			.filter(func(s: String) -> bool: return not s.is_empty())


## Was am Monster steht; bei SCENARIO_TO_TERM das erste Fallbeispiel (question würfelt).
static func prompt_of(term: Dictionary, direction: String) -> String:
	match direction:
		TERM_TO_DEF:
			return str(term.get("term", ""))
		SCENARIO_TO_TERM:
			var scenarios := scenarios_of(term)
			return str(scenarios[0]) if not scenarios.is_empty() else ""
	return str(term.get("definition", ""))


static func answer_of(term: Dictionary, direction: String) -> String:
	return str(term.get("definition" if direction == TERM_TO_DEF else "term", ""))


## Die falschen Antworten in Vorrangfolge: eigene `wrong_definitions` (Begriff → Definition)
## bzw. die Begriffe aus `confused_with` (Richtung zum Begriff), dann andere Begriffe
## desselben Themas, dann der übrigen Unit. Jede Stufe gemischt, keine doppelt, keine gleich
## der richtigen.
static func distractors(term: Dictionary, direction: String, terms: Array,
		rng: RandomNumberGenerator) -> Array:
	var tiers: Array = [[], [], []]
	var confused: Array = Array(term.get("confused_with", [])).map(func(id): return str(id))
	if direction == TERM_TO_DEF:
		tiers[0] = Array(term.get("wrong_definitions", [])).map(func(d): return str(d))
	for other: Dictionary in terms:
		if str(other["id"]) == str(term["id"]):
			continue
		var tier := 1 if str(other.get("topic", "")) == str(term.get("topic", "")) else 2
		if direction != TERM_TO_DEF and str(other["id"]) in confused:
			tier = 0
		(tiers[tier] as Array).append(answer_of(other, direction))
	var seen := {_key(answer_of(term, direction)): true}
	var out: Array = []
	for tier: Array in tiers:
		_shuffle(tier, rng)
		for text in tier:
			var key := _key(str(text))
			if key.is_empty() or seen.has(key):
				continue
			seen[key] = true
			out.append(str(text))
	return out


## Eine Frage mit ihren Karten: { learnable_id, direction, term_id, prompt, options, answer }.
## `answer` ist der Index der richtigen Karte. Gibt es keine drei falschen, sind es weniger.
static func question(term: Dictionary, direction: String, terms: Array,
		rng: RandomNumberGenerator) -> Dictionary:
	var options: Array = distractors(term, direction, terms, rng).slice(0, CHOICES - 1)
	var answer := rng.randi_range(0, options.size())
	options.insert(answer, answer_of(term, direction))
	var prompt := prompt_of(term, direction)
	if direction == SCENARIO_TO_TERM:
		var scenarios := scenarios_of(term)
		prompt = str(scenarios[rng.randi_range(0, scenarios.size() - 1)])
	return {
		"learnable_id": learnable_id(direction, str(term["id"])),
		"direction": direction, "term_id": str(term["id"]),
		"prompt": prompt, "options": options, "answer": answer,
		"objective_line": objective_line(term),
	}


## Die Fragen einer Welle: die ersten bis zu `size` aus `ordered`, nie zwei zum selben
## Begriff. `ordered` sind Fragen (questions) in der Reihenfolge der Auswahl
## (WaveGenerator.ordered, ADR 0018). `used` (learnable_id -> true) sind die Fragen, die
## diese Welle schon hatte; ihre Begriffe kommen nicht noch einmal.
static func pick_wave(ordered: Array, used: Dictionary, size: int) -> Array:
	var out: Array = []
	var terms_in_wave := {}
	for q in ordered:
		if used.has(str(q["learnable_id"])):
			terms_in_wave[str((q["term"] as Dictionary)["id"])] = true
	for q in ordered:
		if out.size() >= size:
			break
		var term_id := str((q["term"] as Dictionary)["id"])
		if used.has(str(q["learnable_id"])) or terms_in_wave.has(term_id):
			continue
		out.append(q)
		terms_in_wave[term_id] = true
	return out


static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp


## Vergleichsschlüssel: Groß-/Kleinschreibung und Rand egal.
static func _key(text: String) -> String:
	return text.strip_edges().to_lower()
