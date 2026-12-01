class_name FrenchMorphology
extends RefCounted
## Bildet das Präsens der regelmäßigen -er-Verben und ordnet jede Person einer Endung als
## Lerneinheit zu (ADR 0032, Nachtrag 2). Rein: bekommt das Lemma und kennt weder Registry
## noch Lernstand. Dieselbe Schnittstelle wie LatinMorphology (Endings.morphology).
##
## Eine Zelle ist { cell: "pres.<person>", form, unit: "pres.er.<person>" }.

const TABLES := ["pres"]
const CELLS := {"pres": ["1sg", "2sg", "3sg", "1pl", "2pl", "3pl"]}
const ENDINGS := {"pres": {"er": ["e", "es", "e", "ons", "ez", "ent"]}}
## Personen, deren Stamm *é* zu *è* öffnet (préférer → préfère, préférons).
const OPEN_STEM := ["1sg", "2sg", "3sg", "3pl"]
## Subjekte je Person; das erste steht in der gezeigten Lösung.
const SUBJECTS := {"1sg": ["je"], "2sg": ["tu"], "3sg": ["il", "elle", "on"],
		"1pl": ["nous"], "2pl": ["vous"], "3pl": ["ils", "elles"]}

const CLASS_LABELS := {"er": "-er-Verben"}
const TABLE_LABELS := {"pres": "Präsens"}
const CELL_LABELS := {"1sg": "je", "2sg": "tu", "3sg": "il/elle/on", "1pl": "nous",
		"2pl": "vous", "3pl": "ils/elles"}

const _VOWELS := "aeiouyéèêëàâîïôûùœ"
## Platzhalter und Präpositionen, die im Lemma neben dem Infinitiv stehen dürfen.
const _EXTRAS := ["qn", "qc", "qch", "à", "de"]


## Der form_type in `lexeme_forms`, unter dem ein Wort eine Zelle ausgeschrieben trägt.
static func form_type_of(cell: String) -> String:
	return "fr_%s_%s" % [cell.get_slice(".", 0), cell.get_slice(".", 1)]


## Der Infinitiv eines Lemmas ohne Ergänzungen („pardonner (à qn)" → „pardonner"), leer,
## wenn mehr als ein Wort bleibt oder das Verb reflexiv ist.
static func infinitive(lemma: String) -> String:
	var bare := RegEx.create_from_string("\\(.*?\\)").sub(lemma, "", true)
	var words: Array = []
	for word in bare.replace("/", " ").split(" ", false):
		if not word in _EXTRAS:
			words.append(word)
	if words.size() != 1:
		return ""
	var out: String = words[0]
	return "" if out.begins_with("s'") else out


## Stamm und Stammregeln eines regelmäßigen -er-Verbs, leer, wenn die Regel es nicht
## bestimmt: *aller*, -yer, und *e* vor einem Konsonanten (lever → lève, aber appeler →
## appelle) sind nicht ableitbar.
static func verb_class(lemma: String) -> Dictionary:
	var inf := infinitive(lemma)
	if not inf.ends_with("er") or inf == "aller" or inf.ends_with("yer") or inf.length() < 4:
		return {}
	var stem := inf.left(-2)
	var vowel := -1
	for i in range(stem.length() - 1, -1, -1):
		if _VOWELS.contains(stem[i]):
			vowel = i
			break
	if vowel < 0:
		return {}
	var tail := stem.substr(vowel + 1)
	var opens := false
	if stem[vowel] == "e" and _single_consonant(tail):
		return {}
	if stem[vowel] == "é" and not tail.is_empty():
		opens = true
	return {"class": "er", "stem": stem, "vowel": vowel if opens else -1}


## Ein Konsonant, auch mit *l*/*r* dahinter (lever, sevrer), oder *ch*.
static func _single_consonant(tail: String) -> bool:
	if tail.length() == 1 or tail == "ch":
		return true
	return tail.length() == 2 and tail[1] in ["l", "r"] and not tail[0] in ["l", "r"]


## Die gefragten Zellen eines Verbs nach der Regel, leer ohne Klasse.
static func verb_cells(lemma: String) -> Array:
	var info := verb_class(lemma)
	if info.is_empty():
		return []
	var stem: String = info["stem"]
	var out: Array = []
	var cells: Array = CELLS["pres"]
	for i in cells.size():
		var cell: String = cells[i]
		var ending: String = ENDINGS["pres"]["er"][i]
		var base := stem
		if int(info["vowel"]) >= 0 and cell in OPEN_STEM:
			base = stem.left(int(info["vowel"])) + "è" + stem.substr(int(info["vowel"]) + 1)
		if ending.begins_with("o") and stem.ends_with("g"):
			base += "e"
		elif ending.begins_with("o") and stem.ends_with("c"):
			base = base.left(-1) + "ç"
		out.append({"cell": "pres." + cell, "form": base + ending, "unit": "pres.er." + cell})
	return out


## Was als Antwort zählt: die Form mit jedem Subjekt (das erste wird gezeigt) und allein.
static func answers(cell: String, form: String) -> Array:
	var out: Array = []
	for subject in SUBJECTS.get(cell.get_slice(".", 1), []):
		if subject == "je" and (_VOWELS.contains(form[0]) or form.begins_with("h")):
			out.append("j'" + form)
		else:
			out.append("%s %s" % [subject, form])
	out.append(form)
	return out


static func unit_at(table: String, cls: String, index: int) -> String:
	return "%s.%s.%s" % [table, cls, CELLS[table][index]]


static func ending_text(table: String, cls: String, index: int) -> String:
	return "-" + str(ENDINGS[table][cls][index])


## Die Gruppe einer Lerneinheit: „pres.er".
static func group_of(unit: String) -> String:
	return "%s.%s" % [unit.get_slice(".", 0), unit.get_slice(".", 1)]


## „Präsens, -er-Verben".
static func group_label(group: String) -> String:
	return "%s, %s" % [TABLE_LABELS.get(group.get_slice(".", 0), group),
			CLASS_LABELS.get(group.get_slice(".", 1), "")]


## Was in der Aufgabe hinter dem Pfeil steht: „Präsens, nous".
static func cell_label(cell: String) -> String:
	return "%s, %s" % [TABLE_LABELS.get(cell.get_slice(".", 0), ""),
			CELL_LABELS.get(cell.get_slice(".", 1), cell)]


## „-er-Verben: Präsens, nous".
static func unit_label(unit: String) -> String:
	var bits := unit.split(".")
	if bits.size() != 3:
		return unit
	return "%s: %s" % [CLASS_LABELS.get(bits[1], bits[1]), cell_label("%s.%s" % [bits[0], bits[2]])]


static func units_of_group(group: String) -> Array:
	var out: Array = []
	for i in CELLS[group.get_slice(".", 0)].size():
		out.append(unit_at(group.get_slice(".", 0), group.get_slice(".", 1), i))
	return out


static func all_groups() -> Array:
	return ["pres.er"]


## Was eine Lerneinheit in der Abfragewahl der Karte ist: ihre Zeit.
static func content_part(unit: String) -> String:
	return unit.get_slice(".", 0)


## Die Tabellen einer Art in Endings-Sheets („conj"); Französisch hat keine Deklination.
static func sheet_tables(kind: String) -> Array:
	return TABLES if kind == "conj" else []


## Spaltenköpfe einer Art: Klasse -> kurz.
static func sheet_columns(kind: String) -> Dictionary:
	return {"er": "-er"} if kind == "conj" else {}


static func class_label(_kind: String, cls: String) -> String:
	return str(CLASS_LABELS.get(cls, cls))
