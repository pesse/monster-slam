extends GdUnitTestSuite
## Die installierten Lückentexte (ADR 0041) sind spielbar: Lückenzahl, jede Lücke ein bekanntes
## Wort, eine Form-Lücke eine vorhandene Form, deren Wert die Lösung annimmt.


func _forms_of(lexeme_id: String) -> Dictionary:
	var out := {}
	for form in ContentRegistry.all("lexeme_forms"):
		if str(form.get("lexeme_id", "")) == lexeme_id:
			out[str(form.get("form_type", ""))] = str(form.get("value", ""))
	return out


func test_every_text_is_playable() -> void:
	var evaluator := AnswerEvaluator.new()
	for cloze in ContentRegistry.all("cloze"):
		var id := str(cloze.get("id", ""))
		assert_bool(ClozeBoss.is_valid(cloze)).override_failure_message(id).is_true()
		for tag in cloze.get("grammar_tags", []):
			assert_str(GrammarRules.rule_for(str(tag))).override_failure_message(
					"%s: %s" % [id, tag]).is_not_empty()
		for gap in cloze.get("gaps", []):
			var lexeme := str(gap.get("lexeme_id", ""))
			assert_dict(ContentRegistry.get_entry("lexemes", lexeme)) \
					.override_failure_message("%s: %s" % [id, lexeme]).is_not_empty()
			assert_bool(evaluator.evaluate_answers(gap.get("accepted", []), str(gap["answer"]))) \
					.override_failure_message("%s: %s" % [id, gap["answer"]]).is_true()
			var form := str(gap.get("form", ""))
			if form.is_empty():
				continue
			var forms := _forms_of(lexeme)
			assert_bool(forms.has(form)).override_failure_message(
					"%s: %s ohne %s" % [id, lexeme, form]).is_true()
			assert_bool(evaluator.evaluate_answers(gap.get("accepted", []), str(forms.get(form, "")))) \
					.override_failure_message("%s: %s" % [id, forms.get(form, "")]).is_true()
