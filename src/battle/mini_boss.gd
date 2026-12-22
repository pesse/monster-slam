class_name MiniBoss
extends RefCounted
## Der Mini-Boss am Ende jeder fünften Welle (EVERY, ADR 0034): ein Wort mit Formen, gefragt in
## der Grundform. Wer es trifft, sprengt es in seine Formen, jede ein kleines Monster.
## Tempo, Punkte und Erfahrung jedes Teils kommen wie sonst aus `t - c`.

## Jede so vielte Welle endet mit einem Mini-Boss.
const EVERY := 5
## So viele Formen braucht ein Wort mindestens, so viele Splitter werden höchstens daraus.
const MIN_SPLITS := 2
const MAX_SPLITS := 4
## So lange (s Spielzeit) steht seine Ankündigung, bevor er erscheint.
const ANNOUNCE_LEAD := 2.5
## Anteil seines Tempos: der Boss läuft langsamer, damit die Splitter noch Weg haben.
const PACE := 0.6
## Vielfaches des Schadens, wenn er die Festung erreicht.
const DAMAGE_FACTOR := 2.0
## Sein Modell, und als wie viel größer es ohne diesen Eintrag (älterer game-Pack) erscheint.
const MONSTER_ID := "monster.mini_boss"
const FALLBACK_SCALE := 1.3
## Die Splitter landen mindestens so weit (m) vor der Festung.
const SPLIT_MIN_DISTANCE := 12.0
## Seitlicher Abstand (m) der Splitter voneinander.
const SPLIT_SPACING := 2.5


## Die Arten der Mini-Bosse (ADR 0043), in der Reihenfolge der Wahl auf der Buchkarte.
const KINDS := ["forms", "cloze", "duel"]


## Die gewählten Arten: alle aus KINDS ohne `off` (UserSettings.mini_boss_off).
static func kinds_without(off: Array) -> Array:
	return KINDS.filter(func(kind: String) -> bool: return not kind in off)


## Die Arten, die mit den Aufgaben aus `candidates` (WaveGenerator.candidates) auftreten
## können, nach denselben Bedingungen wie im Kampf, in der Reihenfolge von KINDS.
static func kinds_in(candidates: Array, cloze_texts: Array) -> Array:
	var possible := {
		"forms": not choose(candidates).is_empty(),
		"cloze": not ClozeBoss.choose(cloze_texts, candidates).is_empty(),
		"duel": not DuelBoss.tasks(candidates).is_empty(),
	}
	return KINDS.filter(func(kind: String) -> bool: return possible[kind])


## Endet die Welle `wave_number` mit einem Mini-Boss?
static func due(wave_number: int) -> bool:
	return wave_number > 0 and wave_number % EVERY == 0


## Wählt aus einer WaveGenerator.listing() das Wort des Bosses: das erste mit einer
## Übersetzung und mindestens MIN_SPLITS Formaufgaben. Gibt Stellen in `listing` zurück,
## {boss: int, splits: [int, …]}, oder {}. Ein Wort in `exclude` (Lexem-Id -> true) und
## eine Übersetzung mit der Lösung auf dem Schild (`help`) kommen nur, wenn sonst keins geht.
## Gefragt wird lieber aus dem Deutschen, dann ist die Lösung die Grundform. `prefer`
## (Lexem-Id) kommt vor allen anderen, wenn es geht: der Boss einer gerasteten Welle.
static func choose(listing: Array, exclude: Dictionary = {}, prefer := "") -> Dictionary:
	var words := {}
	var order: Array = []
	for i in listing.size():
		var c: Dictionary = listing[i]
		var id := str(c["source"].get("id", ""))
		if not words.has(id):
			words[id] = {"boss": [], "splits": []}
			order.append(id)
		var definition: Dictionary = c["definition"]
		if str(definition.get("task_type", "")) == "translate":
			words[id]["boss"].append(i)
		elif not str(definition.get("requires_form", "")).is_empty():
			words[id]["splits"].append(i)
	if order.has(prefer):
		order.erase(prefer)
		order.push_front(prefer)
	for strict in [[true, true], [false, true], [true, false], [false, false]]:
		for id in order:
			if strict[0] and exclude.has(id):
				continue
			var word: Dictionary = words[id]
			if (word["splits"] as Array).size() < MIN_SPLITS:
				continue
			var boss := _boss_of(listing, word["boss"], strict[1])
			if boss >= 0:
				return {"boss": boss, "splits": (word["splits"] as Array).slice(0, MAX_SPLITS)}
	return {}


## Die Übersetzung für den Boss, aus dem Deutschen zuerst; -1 ohne passende.
static func _boss_of(listing: Array, indices: Array, no_help: bool) -> int:
	var best := -1
	for i in indices:
		if no_help and bool(listing[i].get("help", false)):
			continue
		if str(listing[i]["definition"].get("direction", "")).begins_with("de_to_"):
			return i
		if best < 0:
			best = i
	return best


## Wo die `count` Splitter eines bei `at` getroffenen Bosses landen: nebeneinander, mittig
## um ihn, nicht näher an der Festung (`goal_z`) als SPLIT_MIN_DISTANCE und innerhalb der
## Bahn (`half_width`).
static func split_positions(at: Vector3, count: int, goal_z: float, half_width: float) -> Array[Vector3]:
	var z := minf(at.z, goal_z - SPLIT_MIN_DISTANCE)
	var span := SPLIT_SPACING * (count - 1)
	var left := clampf(at.x - span / 2.0, -half_width, maxf(-half_width, half_width - span))
	var out: Array[Vector3] = []
	for k in count:
		out.append(Vector3(minf(left + SPLIT_SPACING * k, half_width), 0.0, z))
	return out
