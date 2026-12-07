class_name Learnables
extends RefCounted
## Welche Aufgaben ein Wort anbietet und welche learnable_ids eine Meisterung oder ein Bonus
## braucht: die eine Auswahlregel für Kampf, Festung und Boni (ADR 0009, 0012, 0013, 0026).
## Gerechnet aus ContentRegistry, zwischengespeichert je `ContentRegistry.generation`.

static var _generation := -1
## Lexem-Id -> learnable_ids seiner Meisterung, nur unregelmäßige mit Formaufgaben.
static var _form_requirements: Dictionary = {}
## Bonus-Schlüssel -> learnable_ids seiner Aufgaben.
static var _bonus_ids: Dictionary = {}


## Die `extra`-Bausteine (TaskResolver), mit denen eine Definition auf ein Lexem passt, leer,
## wenn nicht; Sprache, `excluded_task_types` und Typ nach Lexeme.takes. `scope` filtert
## Formen über ContentRegistry.form_task_in_scope, leer zählt jede.
static func instances(definition: Dictionary, source: Dictionary, scope: Array = []) -> Array:
	# Eine Endung gehört zu keinem Wort (WaveGenerator._ending_choices).
	if str(definition.get("task_type", "")) == Endings.TASK_TYPE:
		return []
	if not Lexeme.takes(source, definition):
		return []
	var source_id := str(source.get("id", ""))
	var relation_req := str(definition.get("requires_relation", ""))
	if relation_req != "":
		var out: Array = []
		for rel in ContentRegistry.relations_of(source_id, relation_req):
			var target_id := str(rel.get("to_lexeme_id", ""))
			if target_id != "":
				out.append({"target_lexeme_id": target_id})
		return out
	var form_req := str(definition.get("requires_form", ""))
	if form_req != "":
		var forms := ContentRegistry.forms_for(source_id, form_req, scope)
		return [{"form_type": form_req}] if forms.any(func(f):
				return ContentRegistry.form_task_in_scope(f, scope)) else []
	# Buchsätze nur im gewählten Bonus (ADR 0026), nie im leeren Scope.
	if bool(definition.get("requires_example", false)):
		if not ContentRegistry.examples_in_scope(source, scope):
			return []
		return Lexeme.examples(source).map(func(e): return {"example_key": str(e["key"])})
	return [{}]


## Alle learnable_ids eines Lexems, ohne Scope.
static func of(lexeme: Dictionary) -> Array:
	var ids: Array = []
	for definition in ContentRegistry.task_definitions.values():
		for extra in instances(definition, lexeme):
			ids.append(_id(definition, lexeme, extra))
	return ids


## Die learnable_ids der Formaufgaben zu `lexeme` für `form_types` (form_type -> true).
static func form_task_ids(lexeme: Dictionary, form_types: Dictionary) -> Array:
	var ids: Array = []
	for definition in ContentRegistry.task_definitions.values():
		var form_type := str(definition.get("requires_form", ""))
		if form_types.has(form_type) and Lexeme.takes(lexeme, definition):
			ids.append(_id(definition, lexeme, {"form_type": form_type}))
	return ids


## Die learnable_ids der Buchsätze eines Lexems.
static func example_task_ids(lexeme: Dictionary) -> Array:
	var ids: Array = []
	var examples := Lexeme.examples(lexeme)
	for definition in ContentRegistry.task_definitions.values():
		if not bool(definition.get("requires_example", false)) \
				or not Lexeme.takes(lexeme, definition):
			continue
		for example in examples:
			ids.append(_id(definition, lexeme, {"example_key": str(example["key"])}))
	return ids


## Was für die Meisterung eines Wortes sitzen muss: beide Richtungen, bei `irregular: true`
## dazu die Formaufgaben ohne Bonus-Formen (ADR 0009, 0012).
static func mastery_ids(lexeme: Dictionary) -> Array:
	var lexeme_id := str(lexeme.get("id", ""))
	var ids: Array = []
	for direction in Lexeme.mastery_directions(Lexeme.language(lexeme)):
		ids.append(TaskResolver.learnable_id("translate", direction, lexeme_id))
	ids.append_array(_irregular_form_ids(lexeme))
	return ids


## Lexem-Id -> learnable_ids, die ein unregelmäßiges Verb für seine Meisterung braucht.
static func form_requirements() -> Dictionary:
	_refresh()
	return _form_requirements


## Die learnable_ids der Aufgaben eines Bonus aus ContentRegistry.bonuses(): Formaufgaben
## seiner Formart, Buchsätze oder die Meisterung seiner Wörter (Wort-Bonus).
static func bonus_task_ids(bonus: Dictionary) -> Array:
	_refresh()
	var key := str(bonus.get("key", ""))
	if not _bonus_ids.has(key):
		_bonus_ids[key] = _bonus_ids_of(bonus)
	return _bonus_ids[key]


static func _bonus_ids_of(bonus: Dictionary) -> Array:
	var form_type := str(bonus.get("form_type", ""))
	var ids: Array = []
	for lexeme_id in bonus.get("lexeme_ids", []):
		var lexeme: Dictionary = ContentRegistry.lexemes.get(lexeme_id, {})
		var found: Array
		if not form_type.is_empty():
			found = form_task_ids(lexeme, {form_type: true})
		elif str(bonus.get("topic", "")) == ContentRegistry.EXAMPLE_TOPIC:
			found = example_task_ids(lexeme)
		else:
			found = mastery_ids(lexeme)
		for id in found:
			if not id in ids:
				ids.append(id)
	return ids


static func _irregular_form_ids(lexeme: Dictionary) -> Array:
	if not bool(lexeme.get("irregular", false)):
		return []
	var form_types := {}
	for form in ContentRegistry.forms_for(str(lexeme.get("id", ""))):
		if ContentRegistry.bonus_of_form(form).is_empty():
			form_types[str(form.get("form_type", ""))] = true
	return form_task_ids(lexeme, form_types)


static func _refresh() -> void:
	if _generation == ContentRegistry.generation:
		return
	_generation = ContentRegistry.generation
	_bonus_ids.clear()
	_form_requirements.clear()
	for lexeme_id in ContentRegistry.lexemes:
		var lexeme: Dictionary = ContentRegistry.lexemes[lexeme_id]
		if not _irregular_form_ids(lexeme).is_empty():
			_form_requirements[lexeme_id] = mastery_ids(lexeme)


static func _id(definition: Dictionary, lexeme: Dictionary, extra: Dictionary) -> String:
	return TaskResolver.learnable_id(str(definition.get("task_type", "")),
			str(definition.get("direction", "")), str(lexeme.get("id", "")), extra)
