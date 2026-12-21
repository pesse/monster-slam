extends GdUnitTestSuite
## Die installierten Lückentexte (ADR 0041) sind spielbar: Lückenzahl, jede Lücke ein bekanntes
## Wort, eine Form-Lücke eine vorhandene Form, von deren Werten die Lösung einen annimmt; eine
## Lücke mit Fachbegriff ein Begriff derselben Unit, dessen Name die Lösung annimmt.


func _forms_of(lexeme_id: String) -> Dictionary:
	var out := {}
	for form in ContentRegistry.all("lexeme_forms"):
		if str(form.get("lexeme_id", "")) == lexeme_id:
			var kind := str(form.get("form_type", ""))
			out[kind] = out.get(kind, []) + [str(form.get("value", ""))]
	return out


func test_every_text_is_playable() -> void:
	var evaluator := AnswerEvaluator.new()
	for cloze in ContentRegistry.all("cloze"):
		var id := str(cloze.get("id", ""))
		assert_bool(ClozeBoss.is_valid(cloze)).override_failure_message(id).is_true()
		for tag in cloze.get("grammar_tags", []):
			assert_str(GrammarRules.rule_for(str(tag))).override_failure_message(
					"%s: %s" % [id, tag]).is_not_empty()
		var terms := {}
		for term in ContentRegistry.terms_of(str(cloze.get("book", "")), int(cloze.get("unit", 0))):
			terms[str(term["id"])] = term
		for gap in cloze.get("gaps", []):
			if gap.has("term_id"):
				var term: Dictionary = terms.get(str(gap["term_id"]), {})
				assert_dict(term).override_failure_message("%s: %s" % [id, gap["term_id"]]) \
						.is_not_empty()
				assert_bool(evaluator.evaluate_answers(gap.get("accepted", []),
						str(term.get("term", "")))).override_failure_message(
						"%s: %s" % [id, term.get("term", "")]).is_true()
				continue
			var lexeme := str(gap.get("lexeme_id", ""))
			assert_dict(ContentRegistry.get_entry("lexemes", lexeme)) \
					.override_failure_message("%s: %s" % [id, lexeme]).is_not_empty()
			assert_bool(evaluator.evaluate_answers(gap.get("accepted", []), str(gap["answer"]))) \
					.override_failure_message("%s: %s" % [id, gap["answer"]]).is_true()
			var tense := str(gap.get("tense", ""))
			if not tense.is_empty():
				assert_bool(gap.has("form") or ClozeBoss.FORM_LABELS.keys().any(
						func(prefix): return tense.begins_with(prefix))) \
						.override_failure_message("%s: Zeit %s" % [id, tense]).is_true()
			var form := str(gap.get("form", ""))
			if form.is_empty():
				continue
			var forms := _forms_of(lexeme)
			assert_bool(forms.has(form)).override_failure_message(
					"%s: %s ohne %s" % [id, lexeme, form]).is_true()
			var hit := (forms.get(form, []) as Array).any(
					func(value): return evaluator.evaluate_answers(gap.get("accepted", []), value))
			assert_bool(hit).override_failure_message("%s: %s" % [id, forms.get(form, [])]).is_true()
