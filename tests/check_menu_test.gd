extends GdUnitTestSuite
## CheckMenu: Wahl mit `alone` und Schalter (`switch`), die außerhalb der Wahl stehen.


func _menu() -> CheckMenu:
	var menu: CheckMenu = auto_free(CheckMenu.new())
	add_child(menu)
	menu.set_options([{"text": "Alle", "value": "all", "alone": true}, {"heading": ""},
			{"text": "A", "value": "a"}, {"text": "B", "value": "b"}, {"heading": "Schalter"},
			{"text": "X", "value": "x", "switch": true}, {"text": "Y", "value": "y", "switch": true}])
	return menu


## Ein Schalter zählt nicht zur Wahl, und ein Eintrag mit `alone` nimmt ihn nicht heraus.
func test_switches_stand_apart_from_the_choice() -> void:
	var menu := _menu()
	menu.set_switch_values(["x", "y"])
	menu.set_values(["a"])
	assert_array(menu.values()).is_equal(["a"])
	assert_array(menu.switch_values()).is_equal(["x", "y"])
	menu._on_id_pressed(0)
	assert_array(menu.values()).is_equal(["all"])
	assert_array(menu.switch_values()).is_equal(["x", "y"])
	menu._on_id_pressed(5)
	assert_array(menu.values()).is_equal(["all"])
	assert_array(menu.switch_values()).is_equal(["y"])
	assert_str(menu.text).is_equal("Alle ▾")


## Neue Einträge und eine neue Wahl lassen die Schalter stehen.
func test_switches_survive_new_options_and_choices() -> void:
	var menu := _menu()
	menu.set_switch_values(["y"])
	menu.set_values([])
	menu.clear_checks()
	menu.set_options([{"text": "A", "value": "a"}, {"text": "Y", "value": "y", "switch": true}])
	assert_array(menu.switch_values()).is_equal(["y"])


## Ein gesperrter Schalter zeigt kein Häkchen und zählt nicht im Untermenü, bleibt aber an.
func test_a_disabled_switch_shows_no_check() -> void:
	var menu := _menu()
	menu.set_switch_values(["x", "y"])
	menu.disable_values(["y"])
	var sub: PopupMenu = menu.get_popup().get_item_submenu_node(
			menu.get_popup().get_item_index(4))
	assert_bool(sub.is_item_checked(sub.get_item_index(5))).is_true()
	assert_bool(sub.is_item_checked(sub.get_item_index(6))).is_false()
	assert_str(menu.get_popup().get_item_text(menu.get_popup().get_item_index(4))) \
			.is_equal("Schalter (1)")
	assert_array(menu.switch_values()).is_equal(["x", "y"])
