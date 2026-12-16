extends GdUnitTestSuite
## Die Rahmenknöpfe: derselbe Rahmen in jedem Zustand, gleich dick bei jeder Größe.

const THEME_PATH := "res://scenes/ui/ui_theme.tres"
const VARIATIONS := ["FrameButton", "FrameButtonGold", "MainMenuButton", "MainMenuPlay",
	"IntroSmallButton", "WindowButton", "WindowPrimary", "WindowToggle", "ActionButton",
	"SectionButton", "AnswerCard", "IntroCard", "LibraryArrow"]
const STATES := ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]
## Breite des Rahmens an den Seiten samt durchsichtigem Saum, in Texturpixeln.
const RIM_SIDE := 14.0
## Fläche eines Hauptmenü-Knopfs in Texturpixeln.
const BUTTON_AREA := Vector2(668, 78)


func _style(variation: String, state: String) -> FrameStyle:
	var button: Button = auto_free(Button.new())
	button.theme = load(THEME_PATH)
	button.theme_type_variation = variation
	add_child(button)
	return button.get_theme_stylebox(state) as FrameStyle


func test_every_state_draws_the_same_frame() -> void:
	var first := _style("FrameButton", "normal")
	for variation: String in VARIATIONS:
		for state: String in STATES:
			var style := _style(variation, state)
			var where := "%s/%s" % [variation, state]
			assert_object(style).override_failure_message(where + " ist kein FrameStyle").is_not_null()
			if style == null:
				continue
			assert_array([style.scale, style.slice_left, style.slice_top, style.slice_right,
					style.slice_bottom]).override_failure_message(where).is_equal([first.scale,
					first.slice_left, first.slice_top, first.slice_right, first.slice_bottom])
			assert_vector(style.texture.get_size()).override_failure_message(where) \
					.is_equal(first.texture.get_size())


func test_fields_share_the_button_frame() -> void:
	var button := _style("FrameButton", "normal")
	for type: String in ["LineEdit", "TextEdit"]:
		for state: String in ["normal", "focus", "read_only"]:
			var style := (load(THEME_PATH) as Theme).get_stylebox(state, type) as FrameStyle
			var where := "%s/%s" % [type, state]
			assert_object(style).override_failure_message(where + " ist kein FrameStyle").is_not_null()
			if style == null:
				continue
			assert_array([style.scale, style.slice_left, style.slice_top, style.slice_right,
					style.slice_bottom]).override_failure_message(where).is_equal([button.scale,
					button.slice_left, button.slice_top, button.slice_right, button.slice_bottom])
			assert_bool(style.fill.a > 0.0).override_failure_message(where).is_equal(state != "focus")


## Glieder einer Leiste: derselbe Rahmen, offen genau zu den Nachbarn.
func test_segments_share_the_button_frame() -> void:
	var button := _style("FrameButton", "normal")
	var open := {"SegmentFirst": [false, true], "SegmentMid": [true, true],
		"SegmentLast": [true, false]}
	for variation: String in open:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var style := _style(variation, state)
			var where := "%s/%s" % [variation, state]
			assert_object(style).override_failure_message(where + " ist kein FrameStyle").is_not_null()
			if style == null:
				continue
			assert_array([style.scale, style.slice_left, style.slice_top, style.slice_right,
					style.slice_bottom]).override_failure_message(where).is_equal([button.scale,
					button.slice_left, button.slice_top, button.slice_right, button.slice_bottom])
			assert_array([style.open_left, style.open_right]).override_failure_message(where) \
					.is_equal(open[variation])


## Ab 44 px Höhe und Breite schrumpfen die Ecken nicht, der Rahmen bleibt also gleich dick.
func test_corners_fit_into_the_smallest_button() -> void:
	var style := _style("FrameButton", "normal")
	assert_float((style.slice_left + style.slice_right) * style.scale).is_less_equal(44.0)
	assert_float((style.slice_top + style.slice_bottom) * style.scale).is_less_equal(44.0)


## Die Steinkachel liegt unter jedem Rahmen, nur der Fokusring ist leer.
func test_every_frame_carries_the_stone() -> void:
	for variation: String in VARIATIONS:
		for state: String in STATES:
			var style := _style(variation, state)
			assert_bool(style.surface != null).override_failure_message(
					"%s/%s" % [variation, state]).is_equal(state != "focus")


func test_every_frame_carries_cracks() -> void:
	for variation: String in VARIATIONS:
		for state: String in STATES:
			var cracks := _style(variation, state).cracks
			var where := "%s/%s" % [variation, state]
			assert_bool(cracks != null).override_failure_message(where).is_equal(state != "focus")
			if cracks != null:
				assert_int(cracks.kinds.size()).override_failure_message(where) \
						.is_equal(cracks.regions.size())


func test_neighbours_show_different_cracks() -> void:
	var style := _style("FrameButton", "normal")
	var hover := _style("FrameButton", "hover")
	var row: HBoxContainer = auto_free(HBoxContainer.new())
	add_child(row)
	var seen: Array[int] = []
	for i in 6:
		var button := Button.new()
		row.add_child(button)
		var slot := style.slot_for(button)
		var crack := style.crack_for(slot, BUTTON_AREA)
		assert_dict(hover.crack_for(hover.slot_for(button), BUTTON_AREA)).is_equal(crack)
		if not crack.is_empty():
			assert_array(seen).not_contains([crack.motif])
			seen.append(crack.motif)
	assert_int(seen.size()).is_equal(5)


func test_cracks_spread_over_the_whole_button() -> void:
	var style := _style("FrameButton", "normal")
	var thirds := [0, 0, 0]
	for slot in 60:
		var crack := style.crack_for(slot, BUTTON_AREA)
		if not crack.is_empty():
			var middle: float = (crack.rect as Rect2).get_center().x / BUTTON_AREA.x
			thirds[clampi(int(middle * 3.0), 0, 2)] += 1
	for count: int in thirds:
		assert_int(count).is_greater(5)


func test_free_cracks_do_not_strike_the_text_through() -> void:
	var style := _style("FrameButton", "normal")
	for slot in 60:
		var crack := style.crack_for(slot, BUTTON_AREA)
		if crack.is_empty() or style.cracks.kinds[crack.motif] != CrackSet.Kind.FREE:
			continue
		var middle: float = (crack.rect as Rect2).get_center().y / BUTTON_AREA.y
		assert_float(absf(middle - 0.5)).is_greater(0.15)


## Ein durchgehender Riss endet nie mitten in der Fläche.
func test_through_cracks_fill_the_height() -> void:
	var style := _style("FrameButton", "normal")
	for height: float in [72.0, 130.0, 240.0, 440.0]:
		for slot in 40:
			var crack := style.crack_for(slot, Vector2(400, height))
			if crack.is_empty() or style.cracks.kinds[crack.motif] != CrackSet.Kind.THROUGH:
				continue
			var rect: Rect2 = crack.rect
			assert_float(rect.position.y).is_less_equal(0.01)
			assert_float(rect.end.y).is_greater_equal(height - 0.01)


## Links und rechts ist der Rahmen so dick wie oben und unten: Die Kante reicht von der ersten
## deckenden Stelle bis dorthin, wo sie in die durchsichtige Mitte übergeht.
func test_the_rim_is_equally_thick_on_every_side() -> void:
	for state: String in ["normal", "hover"]:
		var img := _style("FrameButton", state).texture.get_image()
		var middle := img.get_size() / 2
		var thick: Array[int] = []
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var at := Vector2i(middle.x if step.x == 0 else (0 if step.x > 0 else img.get_width() - 1),
					middle.y if step.y == 0 else (0 if step.y > 0 else img.get_height() - 1))
			var count := 0
			while at != middle:
				if img.get_pixelv(at).a > 0.9:
					count += 1
				at += step
			thick.append(count)
		assert_int(thick.max() - thick.min()).override_failure_message("%s: %s" % [state, thick]) \
				.is_less_equal(1)


func test_text_stays_clear_of_the_frame() -> void:
	for variation: String in ["FrameButton", "FrameButtonGold", "AnswerCard"]:
		var style := _style(variation, "normal")
		assert_float(style.get_margin(SIDE_LEFT)).override_failure_message(variation) \
				.is_greater(RIM_SIDE * style.scale)
		assert_float(style.get_margin(SIDE_RIGHT)).override_failure_message(variation) \
				.is_greater(RIM_SIDE * style.scale)


## Das gestreckte Mittelstück ist längs der Streckung einfarbig, sonst verzieht sich etwas.
func test_stretched_parts_carry_no_motif() -> void:
	for state: String in ["normal", "hover", "focus"]:
		var style := _style("FrameButton", state)
		var img := style.texture.get_image()
		var x0 := int(style.slice_left) + 2
		var x1 := img.get_width() - int(style.slice_right) - 3
		var y0 := int(style.slice_top) + 2
		var y1 := img.get_height() - int(style.slice_bottom) - 3
		for y in img.get_height():
			assert_bool(_same(img.get_pixel(x0, y), img.get_pixel(x1, y))) \
					.override_failure_message("%s: Zeile %d" % [state, y]).is_true()
		for x in img.get_width():
			assert_bool(_same(img.get_pixel(x, y0), img.get_pixel(x, y1))) \
					.override_failure_message("%s: Spalte %d" % [state, x]).is_true()


func _same(a: Color, b: Color) -> bool:
	return a.a < 0.01 and b.a < 0.01 or absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) \
			+ absf(a.a - b.a) < 0.05
