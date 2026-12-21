extends GdUnitTestSuite
## Der Verlauf der Lückentexte (ClozeHistory) übersteht einen Neustart, je Profil.

const PROFILE := "zz-cloze-history"


func after_test() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ClozeHistory.new(PROFILE).save_path()))


func test_a_shown_text_is_remembered() -> void:
	var history := ClozeHistory.new(PROFILE)
	history.note_shown("cloze.a", 100)
	history.note_shown("cloze.b", 200)
	history.note_shown("cloze.a", 300)
	assert_dict(ClozeHistory.new(PROFILE).shown()).is_equal({"cloze.a": 300, "cloze.b": 200})


func test_an_empty_id_is_not_booked() -> void:
	var history := ClozeHistory.new(PROFILE)
	history.note_shown("")
	assert_dict(history.shown()).is_empty()
