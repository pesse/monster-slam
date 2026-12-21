class_name ClozeBoss
extends RefCounted
## Der Lückentext-Boss (ADR 0041): ein Golem, der stehen bleibt und einen Text mit Lücken
## zeigt; die Zeit steht, bis abgegeben ist. Jede Lücke zählt wie ein Monster: richtig
## Punkte und Erfahrung, falsch ihr Schaden an der Festung, beides aus `t - c` ihrer Aufgabe.

## Art des Mini-Bosses: Formen (ADR 0034) oder Lückentext; dieselbe nie zweimal hintereinander.
const KIND_FORMS := "forms"
const KIND_CLOZE := "cloze"
## So viele Lücken hat ein Text mindestens und höchstens.
const MIN_GAPS := 4
const MAX_GAPS := 6
## Sein Modell, und als wie viel größer das des Formen-Bosses ohne diesen Eintrag erscheint.
const MONSTER_ID := "monster.mini_boss_cloze"
const FALLBACK_SCALE := 1.6
## Er rennt so weit (m) vom Spawn nach vorn, mit diesem Tempo (m/s), und bleibt stehen.
const RUN_DISTANCE := 8.0
const RUN_SPEED := 4.0
## So lange (s) steht er, bevor die Tafel aufgeht; die Zeit läuft bis dahin.
const STAND_BEFORE_PANEL := 0.8
## Gesuchte Zeiten: Tag aus `grammar_tags` -> Name, wie der Unterricht sie nennt.
const TENSE_LABELS := {
	"past_simple": "Simple Past",
	"present_perfect": "Present Perfect",
	"past_perfect": "Past Perfect",
	"present_simple": "Simple Present",
	"present_continuous": "Present Progressive",
	"future_simple": "will-Future",
	"going_to_future": "going to-Future",
}
## Zeiten, die keine Regel in `GrammarRules` haben: Präfix der Form einer Lücke -> Name.
const FORM_LABELS := {
	"fr_pres_": "Présent",
	"fr_passe_compose": "Passé composé",
	"fr_conditionnel": "Conditionnel",
}
## Sprache der Lücken nach dem Kürzel der Lexem-Id (`lex.<kürzel>.…`); ohne Kürzel Englisch.
const LANGUAGE_NAMES := {"en": "Englisch", "fr": "Französisch", "la": "Latein"}
## „Gesucht“ bei Lücken mit Fachbegriff (Wehrgang).
const TERMS_WANTED := "Fachbegriffe"
## Der Platzhalter einer Lücke im Text: `{n}`, n zählt ab 0 in `gaps`.
const GAP_PATTERN := "\\{(\\d+)\\}"

static var _gap_re: RegEx = RegEx.create_from_string(GAP_PATTERN)


## Was die Lücken von `cloze` verlangen, für die Zeile „Gesucht“: die Zeiten der Formlücken
## (aus `grammar_tags`, sonst aus `FORM_LABELS` nach `form` oder `tense` der Lücke) und ob
## Vokabeln dabei sind, in der Sprache der Lücken. Leer, wenn nichts davon bekannt ist.
static func wanted(cloze: Dictionary) -> String:
	if has_terms(cloze):
		return TERMS_WANTED
	var has_form := false
	var word_language := ""
	var tenses: Array[String] = []
	for gap: Dictionary in cloze.get("gaps", []):
		var form := str(gap.get("form", gap.get("tense", "")))
		if form.is_empty():
			word_language = _language_of(str(gap.get("lexeme_id", "")))
			continue
		has_form = true
		for prefix: String in FORM_LABELS:
			if form.begins_with(prefix) and FORM_LABELS[prefix] not in tenses:
				tenses.append(FORM_LABELS[prefix])
	for tag in cloze.get("grammar_tags", []):
		var label := str(TENSE_LABELS.get(GrammarRules.ALIASES.get(str(tag), str(tag)), ""))
		if has_form and not label.is_empty() and label not in tenses:
			tenses.append(label)
	var parts: Array[String] = []
	if not tenses.is_empty():
		var last := tenses.pop_back() as String
		parts.append("Verben im " + (last if tenses.is_empty()
				else "%s oder %s" % [", ".join(tenses), last]))
	if not word_language.is_empty():
		parts.append("Wörter auf " + word_language)
	return " und ".join(parts)


static func _language_of(lexeme_id: String) -> String:
	var code := lexeme_id.get_slice(".", 1) if lexeme_id.begins_with("lex.") else ""
	return str(LANGUAGE_NAMES.get(code, LANGUAGE_NAMES["en"]))
## Fragt `cloze` Fachbegriffe (Lücken mit `term_id`, Wehrgang) statt Wörter?
static func has_terms(cloze: Dictionary) -> bool:
	return (cloze.get("gaps", []) as Array).any(func(gap) -> bool:
		return gap is Dictionary and gap.has("term_id"))


## Die Art des nächsten Mini-Bosses aus `available` (KIND_*): zufällig, aber nicht `last`,
## solange es eine andere gibt. Leer, wenn keine möglich ist.
static func pick_kind(available: Array, last: String, rng: RandomNumberGenerator) -> String:
	if available.is_empty():
		return ""
	var open := available.filter(func(kind) -> bool: return kind != last)
	if open.is_empty():
		open = available
	return str(open[rng.randi_range(0, open.size() - 1)])


## Der Text in Stücke: {"text": String} oder {"gap": int}, in Lesereihenfolge.
static func segments(text: String) -> Array:
	var out: Array = []
	var at := 0
	for m in _gap_re.search_all(text):
		if m.get_start() > at:
			out.append({"text": text.substr(at, m.get_start() - at)})
		out.append({"gap": int(m.get_string(1))})
		at = m.get_end()
	if at < text.length():
		out.append({"text": text.substr(at)})
	return out


## Ist `cloze` spielbar: MIN_GAPS..MAX_GAPS Lücken, jede genau einmal im Text, jede mit Lösung?
static func is_valid(cloze: Dictionary) -> bool:
	var gaps: Array = cloze.get("gaps", [])
	if gaps.size() < MIN_GAPS or gaps.size() > MAX_GAPS:
		return false
	var seen := {}
	for part in segments(str(cloze.get("text", ""))):
		if part.has("gap"):
			var n := int(part["gap"])
			if n < 0 or n >= gaps.size() or seen.has(n):
				return false
			seen[n] = true
	if seen.size() != gaps.size():
		return false
	for gap in gaps:
		if (gap.get("accepted", []) as Array).is_empty() or str(gap.get("answer", "")).is_empty():
			return false
	return true


## Wählt aus `texts` den Text des Bosses für eine WaveGenerator.listing(): nur einer, dessen
## Lücken alle eine Aufgabe in `listing` haben. Davon der am längsten nicht gezeigte
## (`shown`: Id -> Unix-Zeit des letzten Auftritts, ClozeHistory; nie gezeigt zuerst), bei
## Gleichstand der, dessen Lücken dort im Schnitt zuerst kommen (ADR 0018).
## Rückgabe {cloze: Dictionary, indices: [Stelle in listing je Lücke]} oder {}.
static func choose(texts: Array, listing: Array, shown: Dictionary = {}) -> Dictionary:
	var where := {}
	for i in listing.size():
		var key := _task_key(listing[i])
		if not key.is_empty() and not where.has(key):
			where[key] = i
	var best := {}
	var best_rank := INF
	var best_seen := 0
	for cloze in texts:
		if not (cloze is Dictionary) or not is_valid(cloze):
			continue
		var indices: Array = []
		for gap in cloze["gaps"]:
			var key := gap_key(gap)
			if not where.has(key):
				indices = []
				break
			indices.append(where[key])
		if indices.is_empty():
			continue
		var seen := int(shown.get(str(cloze.get("id", "")), 0))
		var rank := float(indices.reduce(func(a, b): return a + b, 0)) / indices.size()
		if best.is_empty() or seen < best_seen or (seen == best_seen and rank < best_rank):
			best = {"cloze": cloze, "indices": indices}
			best_rank = rank
			best_seen = seen
	return best


## Wonach eine Lücke ihre Aufgabe findet: Lexem und Form, ohne Form die Übersetzung in die
## Fremdsprache (der Hinweis ist dann das deutsche Wort); mit `term_id` die Frage
## Beschreibung → Begriff des Wehrgangs. Eine Lücke mit `tense`, aber ohne `form` verlangt
## eine gebeugte Form ohne eigene Formaufgabe und zählt für die Übersetzung.
static func gap_key(gap: Dictionary) -> String:
	if gap.has("term_id"):
		return "term|%s" % str(gap["term_id"])
	var form := str(gap.get("form", ""))
	return "%s|%s" % [str(gap.get("lexeme_id", "")), form if not form.is_empty() else "translate"]


## Der Schlüssel einer Aufgabe aus WaveGenerator.listing() oder einer Frage des Wehrgangs
## (TermQuiz.questions); "" für eine, auf die keine Lücke zeigen kann.
static func _task_key(candidate: Dictionary) -> String:
	if str(candidate.get("direction", "")) == TermQuiz.DEF_TO_TERM and candidate.has("term"):
		return "term|%s" % str((candidate["term"] as Dictionary).get("id", ""))
	var definition: Dictionary = candidate.get("definition", {})
	var id := str((candidate.get("source", {}) as Dictionary).get("id", ""))
	var form := str(definition.get("requires_form", ""))
	if not form.is_empty():
		return "%s|%s" % [id, form]
	if str(definition.get("task_type", "")) == "translate" \
			and str(definition.get("direction", "")).begins_with("de_to_"):
		return "%s|translate" % id
	return ""


## Wertet die Abgabe aus: je Lücke {hit, exact, answer, marks, missing}. `answer` ist die Form
## des Buchs, die die Auflösung zeigt; nachsichtig getroffen (ADR 0008) heißt `exact` false,
## `marks` und `missing` sind dann die Markierungen des Standbilds (ADR 0010). Leer ist falsch.
static func judge(evaluator: AnswerEvaluator, gaps: Array, typed: Array) -> Array:
	var out: Array = []
	for i in gaps.size():
		var gap: Dictionary = gaps[i]
		var text := str(typed[i]).strip_edges() if i < typed.size() else ""
		var answer := str(gap.get("answer", ""))
		var verdict := evaluator.evaluate(gap.get("accepted", []), text, true) \
				if not text.is_empty() else {"matched": false}
		var hit := bool(verdict.get("matched", false))
		var exact := hit and bool(verdict.get("exact", false)) and bool(verdict.get("complete", false))
		var row := {"hit": hit, "exact": exact, "answer": answer,
				"marks": PackedInt32Array(), "missing": PackedInt32Array()}
		if hit and not exact:
			row["marks"] = AnswerEvaluator.spelling_marks(answer, text)
			row["missing"] = AnswerEvaluator.missing_marks(answer, text)
		out.append(row)
	return out
