extends GdUnitTestSuite
## Spielstand-Code und Server-Spielstand (ADR 0036): Code-Form, Abgleich beim Öffnen,
## was hinausgeht und was hereinkommt. Das Netz selbst prüft
## server/spielstand/test_endpoint.php.
##
## Eigene Ordner unter user://; jede Datei wird einzeln weggeräumt.

const PROGRESS := "user://zz-remote-progress"
const BASE := "user://zz-remote-base"
const SETTINGS := "user://zz-remote-settings.cfg"
const STATE := "user://zz-remote-state.cfg"
const PROFILE := "k7m2-q9xh-4trw"
const SUFFIXES := ["", "_level"]
const NOW := 1_760_100_000_000


func before_test() -> void:
	_cleanup()


func after_test() -> void:
	_cleanup()


func _cleanup() -> void:
	for dir in Backups.generation_dirs(BASE, PROFILE):
		Backups._remove_dir(dir)
	DirAccess.remove_absolute(BASE.path_join(PROFILE))
	DirAccess.remove_absolute(BASE)
	for suffix: String in SUFFIXES:
		DirAccess.remove_absolute(PROGRESS.path_join(Backups.file_name(PROFILE, suffix)))
	DirAccess.remove_absolute(PROGRESS)
	DirAccess.remove_absolute(SETTINGS)
	DirAccess.remove_absolute(STATE)


# --- Code ---------------------------------------------------------------------

func test_code_accepts_groups_and_spaces() -> void:
	assert_str(SaveCode.normalize(" y82Kb-Q9xHm ")).is_equal("y82KbQ9xHm")
	assert_str(SaveCode.pretty("y82KbQ9xHm")).is_equal("y82Kb-Q9xHm")
	assert_str(SaveCode.profile_id("y82KbQ9xHm")).is_equal("y82Kb-Q9xHm")


func test_old_codes_stay_valid() -> void:
	assert_str(SaveCode.normalize("k7m2-q9xh 4trw")).is_equal("K7M2Q9XH4TRW")
	assert_str(SaveCode.pretty("K7M2Q9XH4TRW")).is_equal("K7M2-Q9XH-4TRW")
	assert_str(SaveCode.profile_id(" K7M2-Q9XH-4TRW ")).is_equal(PROFILE)


func test_code_rejects_wrong_length_and_confusable_letters() -> void:
	assert_str(SaveCode.normalize("K7M2Q9XH4TR")).is_empty()
	assert_str(SaveCode.normalize("K7M2Q9XH4TRWX")).is_empty()
	for bad in ["y82KbQ9xH", "y82KbQ9xH0", "y82KbQ9xHO", "y82KbQ9xHo", "y82KbQ9xH1", "y82KbQ9xHI",
			"y82KbQ9xHl"]:
		assert_str(SaveCode.normalize(bad)).is_empty()
	# In alten Codes fehlt auch das L.
	for bad in ["K7M2Q9XH4TR0", "K7M2Q9XH4TR1", "K7M2Q9XH4TRI", "K7M2Q9XH4TRL", "K7M2Q9XH4TRO"]:
		assert_str(SaveCode.normalize(bad)).is_empty()


func test_only_code_shaped_profiles_are_code_profiles() -> void:
	assert_str(SaveCode.of_profile(PROFILE)).is_equal("K7M2Q9XH4TRW")
	assert_str(SaveCode.of_profile("default")).is_empty()
	# Ein Desktop-Profil, das zufällig wie ein Code ohne Striche heißt, bleibt eines.
	assert_str(SaveCode.of_profile("k7m2q9xh4trw")).is_empty()
	assert_str(SaveCode.of_profile("y82Kb-Q9xHm")).is_equal("y82KbQ9xHm")
	# Namen wie „Hanna-Petra“ ergeben eine kleingeschriebene player_id.
	assert_str(SaveCode.of_profile("hanna-petra")).is_empty()


func test_code_profile_keeps_upper_and_lower_case() -> void:
	var settings := auto_free(load("res://src/core/user_settings.gd").new()) as Node
	settings.config_path = SETTINGS
	for code: String in ["y82KbQ9xHm", "K7M2Q9XH4TRW"]:
		var id: String = settings.create_profile(SaveCode.pretty(code), SaveCode.profile_id(code))
		assert_str(SaveCode.of_profile(id)).is_equal(code)
		assert_str(settings.display_name(id)).is_equal(SaveCode.pretty(code))
		assert_bool(id in settings.profiles()).is_true()


## Der eigene Name überlebt das erneute Öffnen des Codes; ohne eigenen gilt der Code.
func test_own_name_survives_opening_the_code_again() -> void:
	var settings := auto_free(load("res://src/core/user_settings.gd").new()) as Node
	settings.config_path = SETTINGS
	var remote := auto_free(load("res://src/core/remote_save.gd").new()) as Node
	remote.settings = settings
	for code: String in ["y82KbQ9xHm", "K7M2Q9XH4TRW"]:
		var id: String = remote._register(code)
		assert_str(settings.display_name(id)).is_equal(SaveCode.pretty(code))
		assert_str(settings.own_name(id)).is_empty()
		settings.set_display_name("Alex", id)
		assert_str(remote._register(code)).is_equal(id)
		assert_str(settings.display_name(id)).is_equal("Alex")
		assert_str(settings.own_name(id)).is_equal("Alex")
		settings.set_display_name(SaveCode.pretty(code), id)
		assert_str(settings.own_name(id)).is_empty()


# --- Abgleich -----------------------------------------------------------------

func test_new_server_state_is_imported_when_nothing_changed_here() -> void:
	assert_str(RemoteSave.decide(3, 2, false, 10, 50)).is_equal("import")
	# Neuer Browser: nie abgeglichen.
	assert_str(RemoteSave.decide(0, -1, false, 0, 0)).is_equal("import")


func test_local_changes_are_uploaded_when_server_unchanged() -> void:
	assert_str(RemoteSave.decide(2, 2, true, 10, 50)).is_equal("upload")
	assert_str(RemoteSave.decide(2, 2, false, 10, 50)).is_equal("none")


func test_both_sides_changed_more_experience_wins() -> void:
	assert_str(RemoteSave.decide(3, 2, true, 80, 50)).is_equal("import")
	assert_str(RemoteSave.decide(3, 2, true, 50, 50)).is_equal("force")
	assert_str(RemoteSave.decide(3, 2, true, 20, 50)).is_equal("force")


func test_server_behind_this_browser_is_overwritten() -> void:
	assert_str(RemoteSave.decide(1, 4, false, 10, 50)).is_equal("force")


# --- Was hinausgeht, was hereinkommt ------------------------------------------

func _generation(xp: int) -> Dictionary:
	SaveStore.write(PROGRESS.path_join(Backups.file_name(PROFILE, "")),
			{"player_id": PROFILE, "records": {"term:term_to_def:t1": {"attempts": 2}}})
	SaveStore.write(PROGRESS.path_join(Backups.file_name(PROFILE, "_level")), {"player_id": PROFILE, "total_xp": xp})
	SaveStore.write(SETTINGS, {})
	var dir := Backups.create(BASE, PROFILE, PROGRESS, SUFFIXES, "test", NOW, SETTINGS)
	return Backups.verify(dir)


func test_upload_carries_profile_files_without_code_or_settings() -> void:
	var files := RemoteSave.encode_generation(_generation(40))
	assert_array(files.keys()).contains_exactly_in_any_order(["", "_level"])
	for text: String in files.values():
		assert_str(text).not_contains(PROFILE)
	assert_str(files["_level"]).contains("\"total_xp\": 40")


## Der Name steht nur in der settings.cfg, auch in der Sicherung, und die geht nie mit.
func test_upload_never_carries_the_own_name() -> void:
	_generation(40)
	var settings := auto_free(load("res://src/core/user_settings.gd").new()) as Node
	settings.config_path = SETTINGS
	settings.create_profile("K7M2-Q9XH-4TRW", PROFILE)
	settings.set_display_name("Geheimname", PROFILE)
	var dir := Backups.create(BASE, PROFILE, PROGRESS, SUFFIXES, "test", NOW + 1000, SETTINGS)
	assert_str(FileAccess.get_file_as_string(dir.path_join("settings.cfg"))).contains("Geheimname")
	var files := RemoteSave.encode_generation(Backups.verify(dir))
	assert_array(files.keys()).contains_exactly_in_any_order(["", "_level"])
	assert_str(JSON.stringify(files)).not_contains("Geheimname")


func test_uploaded_files_come_back_intact() -> void:
	var back := RemoteSave.decode_files(RemoteSave.encode_generation(_generation(40)))
	assert_str(back["error"]).is_empty()
	assert_int(RemoteSave.xp_of(back["data"])).is_equal(40)
	assert_int(int(back["data"][""]["records"]["term:term_to_def:t1"]["attempts"])).is_equal(2)
	# Beim Einspielen bekommt der Stand die player_id des Profils zurück.
	var restored := SaveStore.decode(SaveArchive.files_for(back["data"], PROFILE)["_level"])
	assert_str(str(restored["data"]["player_id"])).is_equal(PROFILE)


func test_damaged_or_foreign_server_files_are_refused() -> void:
	var files := RemoteSave.encode_generation(_generation(40))
	var tampered := files.duplicate()
	tampered["_level"] = str(files["_level"]).replace("40", "4000")
	assert_str(RemoteSave.decode_files(tampered)["error"]).is_equal("damaged")
	assert_str(RemoteSave.decode_files({"_runs": files[""]})["error"]).is_equal("damaged")
	assert_str(RemoteSave.decode_files({"_level": 40})["error"]).is_equal("damaged")
	assert_str(RemoteSave.decode_files([])["error"]).is_equal("damaged")


func test_save_from_newer_app_is_refused() -> void:
	var newer := '{"_save":{"format":99,"sha256":"%s"},"total_xp":1}' % "0".repeat(64)
	assert_str(RemoteSave.decode_files({"_level": newer})["error"]).is_equal("newer")


func test_empty_server_state_decodes_to_nothing() -> void:
	var back := RemoteSave.decode_files({})
	assert_str(back["error"]).is_empty()
	assert_dict(back["data"]).is_empty()
	assert_int(RemoteSave.xp_of(back["data"])).is_equal(0)


func test_remote_save_is_off_outside_the_browser() -> void:
	assert_bool(RemoteSave.enabled()).is_false()


# --- Offline-Modus (ADR 0041) -------------------------------------------------

func _offline_remote() -> Node:
	var settings := auto_free(load("res://src/core/user_settings.gd").new()) as Node
	settings.config_path = SETTINGS
	var remote := auto_free(load("res://src/core/remote_save.gd").new()) as Node
	remote.settings = settings
	remote.state_path = STATE
	# Nie erreicht: im Offline-Modus geht keine Anfrage hinaus.
	remote.endpoint = "http://127.0.0.1:9/spielstand.php"
	return remote


func test_offline_mode_sends_nothing() -> void:
	var remote := _offline_remote()
	remote.set_offline(true)
	var answer: Dictionary = await remote._call({"action": "load", "code": "y82KbQ9xHm"})
	assert_str(str(answer.get("error"))).is_equal("offline")
	assert_int(remote.get_child_count()).is_equal(0)
	assert_bool(remote.settings.offline()).is_true()


func test_unsent_state_is_reported_when_it_changes() -> void:
	var remote := _offline_remote()
	var seen := []
	remote.pending_changed.connect(func() -> void: seen.append(remote.unsent(PROFILE)))
	remote._set_state(PROFILE, 2, true)
	remote._set_state(PROFILE, 2, true)
	remote._set_state(PROFILE, 3, false)
	assert_array(seen).is_equal([true, false])
