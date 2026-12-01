extends GdUnitTestSuite
## Präsens der regelmäßigen -er-Verben als Endungen (ADR 0032, Nachtrag 2).

const MORPH := preload("res://src/learning/french_morphology.gd")


func _forms(cells: Array) -> Dictionary:
	var out := {}
	for c in cells:
		out[c["cell"]] = c["form"]
	return out


func test_a_regular_verb_takes_the_six_endings() -> void:
	var f := _forms(MORPH.verb_cells("parler"))
	assert_array(f.values()).is_equal(["parle", "parles", "parle", "parlons", "parlez", "parlent"])
	assert_str(MORPH.verb_cells("parler")[3]["unit"]).is_equal("pres.er.1pl")


func test_the_lemma_may_carry_complements() -> void:
	assert_str(MORPH.infinitive("pardonner (à qn)")).is_equal("pardonner")
	assert_str(MORPH.infinitive("confier qc à qn")).is_equal("confier")
	assert_str(MORPH.infinitive("éviter de")).is_equal("éviter")
	assert_str(MORPH.infinitive("faire semblant de")).is_empty()
	assert_str(MORPH.infinitive("s'inquiéter")).is_empty()
	assert_str(MORPH.infinitive("se casser qc")).is_empty()


func test_g_and_c_keep_their_sound_before_o() -> void:
	assert_str(_forms(MORPH.verb_cells("juger"))["pres.1pl"]).is_equal("jugeons")
	assert_str(_forms(MORPH.verb_cells("commencer"))["pres.1pl"]).is_equal("commençons")
	assert_str(_forms(MORPH.verb_cells("commencer"))["pres.2pl"]).is_equal("commencez")


func test_an_accented_e_opens_where_the_ending_is_silent() -> void:
	var f := _forms(MORPH.verb_cells("préférer"))
	assert_str(f["pres.1sg"]).is_equal("préfère")
	assert_str(f["pres.3pl"]).is_equal("préfèrent")
	assert_str(f["pres.1pl"]).is_equal("préférons")
	assert_str(_forms(MORPH.verb_cells("gérer"))["pres.3sg"]).is_equal("gère")
	assert_str(_forms(MORPH.verb_cells("créer"))["pres.3sg"]).is_equal("crée")


## Was die Regel nicht sicher bildet, trägt keine Endung.
func test_unclear_stems_are_left_out() -> void:
	for lemma in ["enlever", "appeler", "acheter", "jeter", "sevrer", "envoyer", "payer",
			"aller", "finir", "attendre"]:
		assert_array(MORPH.verb_cells(lemma)).override_failure_message(lemma).is_empty()
	for lemma in ["regretter", "entrer", "rester", "enfermer", "sembler", "dépenser"]:
		assert_array(MORPH.verb_cells(lemma)).override_failure_message(lemma).has_size(6)


func test_answers_with_and_without_subject() -> void:
	assert_array(MORPH.answers("pres.3sg", "parle")) \
			.is_equal(["il parle", "elle parle", "on parle", "parle"])
	assert_array(MORPH.answers("pres.1sg", "aime")).is_equal(["j'aime", "aime"])
	assert_array(MORPH.answers("pres.1sg", "hésite")).is_equal(["j'hésite", "hésite"])
	assert_array(MORPH.answers("pres.1pl", "parlons")).is_equal(["nous parlons", "parlons"])


func test_groups_and_labels() -> void:
	assert_str(MORPH.group_of("pres.er.1pl")).is_equal("pres.er")
	assert_str(MORPH.group_label("pres.er")).is_equal("Präsens, -er-Verben")
	assert_str(MORPH.cell_label("pres.1pl")).is_equal("Präsens, nous")
	assert_str(MORPH.unit_label("pres.er.3pl")).is_equal("-er-Verben: Präsens, ils/elles")
	assert_str(MORPH.form_type_of("pres.2sg")).is_equal("fr_pres_2sg")
	assert_str(MORPH.content_part("pres.er.2sg")).is_equal("pres")
	assert_array(MORPH.units_of_group("pres.er")).has_size(6)
	assert_str(MORPH.ending_text("pres", "er", 3)).is_equal("-ons")
	for group in MORPH.all_groups():
		for unit in MORPH.units_of_group(group):
			assert_str(MORPH.group_of(unit)).is_equal(group)
			assert_array(WaveGenerator.content_parts("fr")).contains([MORPH.content_part(unit)])
