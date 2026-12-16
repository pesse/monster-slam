extends SceneTree
## Baut die 9-Slice-Rahmen der Knöpfe (assets/ui/buttons/) aus den großen Knopfbildern des
## Hauptmenüs: Ecken aus dem Bild, Kanten über ihre Länge gemittelt, die Mitte durchsichtig
## mit einem Schatten am Rand. Darunter liegen ungestreckt die Steinkachel und die Risse,
## beide für Gold umgefärbt.
##     tools/godot.sh -s res://src/dev/button_frames.gd

const SOURCES := {
	"frame_steel": "res://assets/ui/main_menu/buttons/button_normal.webp",
	"frame_gold": "res://assets/ui/main_menu/buttons/button_highlighted.webp",
}
const OUT_DIR := "res://assets/ui/buttons"

## Alle Maße in Pixeln des Quellbilds (1040 × 192).
const SLICE_X := 84
const SLICE_TOP := 70
const SLICE_BOTTOM := 76
## Länge des gestreckten Mittelstücks im Ergebnis.
const MIDDLE := 56
## Kantenstücke ohne Fugen, aus denen gemittelt wird (von, bis).
const EDGE_X := Vector2i(100, 940)
const EDGE_Y := Vector2i(76, 112)
## Breite des Übergangs von der Ecke in die gemittelte Kante.
const EDGE_BLEND := 10.0
## Das Bild ist um diese Achse (doppelter Wert) links-rechts-symmetrisch.
const MIRROR_X := 1038.5
## Innenkante des Rahmens: links, oben, unten und die Fasen als x + y und y - x.
const INNER := {"left": 39.0, "top": 27.0, "bottom": 165.0, "tl": 104.0, "bl": 89.0}
## Außenkante, ebenso.
const OUTER := {"left": 10.5, "top": 11.5, "bottom": 181.0, "tl": 65.5, "bl": 126.5}
## Dicke aller acht Kanten im Ergebnis; im Quellbild sind Seiten und Schrägen fast doppelt so dick.
const RIM := 15.5
## Proben je Richtung und Pixel beim Stauchen.
const SAMPLES := 3
## Abstand zur Innenkante, über den die Fläche das Bild ablöst (von, bis).
const FILL_BLEND := Vector2(4.0, 9.0)
## Bis zu diesem Abstand geht die Randfarbe in die Flächenfarbe über.
const SHADE_DEPTH := 28.0
## Je Rahmen der Schein am Innenrand, Alpha direkt am Rahmen.
const GLOW := {
	"frame_steel": Color(0.18, 0.23, 0.35, 0.6),
	"frame_gold": Color(0.45, 0.24, 0.03, 0.75),
}
const STONE := "res://assets/ui/buttons/sources/surface_plain.png"
## Goldbraune Farbe je Helligkeit der Steinkachel: dunkel, Fläche, Riss.
const GOLD_TONES: Array[Color] = [Color(0.12, 0.07, 0.03), Color(0.29, 0.18, 0.08),
	Color(1.0, 0.74, 0.3)]
## Helligkeit, bei der die Fläche bzw. ein Riss liegt.
const STONE_MID := 0.165
const STONE_CRACK := 0.6
## Rissmotive auf Grau: dunkler ist Furche, heller ist Lichtkante. Die Reihenfolge ist die,
## in der benachbarte Knöpfe sie bekommen.
const CRACKS := "res://assets/ui/buttons/sources/crack_%02d.png"
const CRACK_ORDER := [1, 4, 6, 8, 2, 9, 5, 3, 7, 10]
const CRACK_KINDS := {1: CrackSet.Kind.THROUGH, 2: CrackSet.Kind.THROUGH,
	3: CrackSet.Kind.THROUGH, 6: CrackSet.Kind.EDGE, 7: CrackSet.Kind.EDGE}
## Farben der Furche und der Lichtkante.
const CRACK_TONES := {
	"cracks_steel": [Color(0.02, 0.03, 0.07), Color(0.62, 0.74, 0.97)],
	"cracks_gold": [Color(0.07, 0.03, 0.0), Color(1.0, 0.78, 0.36)],
}
## Abweichung vom Grau, die noch als Hintergrund gilt.
const CRACK_NOISE := 0.03
const CRACK_GAP := 4
## Kästchen: Außenkante auf einer Leinwand von CHECK_SIZE, danach auf CHECK_SCALE verkleinert.
const CHECK_SIZE := 128
const CHECK_SCALE := 0.25
## Wie SHADE_DEPTH, für die kleine Fläche der Kästchen.
const CHECK_SHADE := 14.0
const CHECK_OUTER := {"left": 7.0, "top": 7.0, "bottom": 120.0, "tl": 40.0, "bl": 87.0}
## Je Kästchen Rahmen, Flächenfarbe, Zeichen (Linienzug) und ob es gesperrt ist.
const CHECK_MARK: Array[Vector2] = [Vector2(40, 65), Vector2(57, 83), Vector2(89, 45)]
const CHECK_DASH: Array[Vector2] = [Vector2(43, 64), Vector2(85, 64)]
const CHECK_DARK := Color(0.024, 0.078, 0.149)
const CHECK_WARM := Color(0.2, 0.115, 0.04)
const CHECKS := {
	"check_off": ["frame_steel", CHECK_DARK, [], false],
	"check_on": ["frame_gold", CHECK_WARM, CHECK_MARK, false],
	"check_mixed": ["frame_gold", CHECK_WARM, CHECK_DASH, false],
	"check_off_disabled": ["frame_steel", CHECK_DARK, [], true],
	"check_on_disabled": ["frame_gold", CHECK_WARM, CHECK_MARK, true],
}
const MARK_WIDTH := 6.5
const MARK_OUTLINE := 4.0
const MARK_TONES: Array[Color] = [Color(1.0, 0.9, 0.5), Color(0.98, 0.66, 0.16)]
const WEBP_QUALITY := 0.92
## Fokus: ein Streif außen um den Rahmen (Abstand von, bis) mit weichem Rand.
const FOCUS_BAND := Vector2(0.0, 6.0)
const FOCUS_SOFT := 2.5
const FOCUS_COLOR := Color(1.0, 0.95, 0.75)
## Verkleinerung des Ergebnisses: bei doppelter Bezugsgröße steht es Pixel für Pixel.
const SCALE := 0.5


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var failed := false
	for frame_name: String in SOURCES:
		var src := Image.load_from_file(ProjectSettings.globalize_path(SOURCES[frame_name]))
		if src == null or src.is_empty():
			push_error("button_frames: '%s' nicht lesbar" % SOURCES[frame_name])
			quit(1)
			return
		src.decompress()
		src.convert(Image.FORMAT_RGBA8)
		failed = not _save(_frame(src, GLOW[frame_name]), frame_name) or failed
	failed = not _save(_focus(), "frame_focus") or failed
	failed = not _save_checks() or failed
	failed = not _save_surfaces() or failed
	failed = not _save_cracks() or failed
	quit(1 if failed else 0)


func _save(img: Image, frame_name: String, by := SCALE) -> bool:
	img.resize(roundi(img.get_width() * by), roundi(img.get_height() * by),
			Image.INTERPOLATE_LANCZOS)
	var path := OUT_DIR.path_join(frame_name + ".webp")
	var err := img.save_webp(ProjectSettings.globalize_path(path), false)
	print("button_frames: %s (%d×%d) %s" % [path, img.get_width(), img.get_height(),
			error_string(err)])
	return err == OK


func _save_checks() -> bool:
	var ok := true
	for check_name: String in CHECKS:
		var spec: Array = CHECKS[check_name]
		var src := Image.load_from_file(ProjectSettings.globalize_path(SOURCES[spec[0]]))
		if src == null or src.is_empty():
			return false
		src.decompress()
		src.convert(Image.FORMAT_RGBA8)
		ok = _save(_check(src, GLOW[spec[0]], spec[1], spec[2], spec[3]), check_name, CHECK_SCALE) and ok
	return ok


func _check(src: Image, glow: Color, fill: Color, mark: Array, disabled: bool) -> Image:
	var out := Image.create_empty(CHECK_SIZE, CHECK_SIZE, false, Image.FORMAT_RGBA8)
	for y in CHECK_SIZE:
		for x in CHECK_SIZE:
			var at := Vector2(x, y)
			var p := Vector2(minf(x, CHECK_SIZE - 1 - x), y)
			var depth := _depth(p, CHECK_OUTER) - RIM
			var color := _sample(src, _unwarp(at, CHECK_OUTER, CHECK_SIZE - 1.0))
			if depth > FILL_BLEND.x:
				var shine := glow.a * (1.0 - smoothstep(FILL_BLEND.x, CHECK_SHADE, depth))
				color = color.lerp(fill.lerp(Color(glow, 1.0), shine),
						smoothstep(FILL_BLEND.x, FILL_BLEND.y, depth))
			var near := INF
			for i in mark.size() - 1:
				near = minf(near, at.distance_to(Geometry2D.get_closest_point_to_segment(at,
						mark[i], mark[i + 1])))
			color = color.lerp(Color(0.08, 0.04, 0.01), 1.0 - smoothstep(MARK_WIDTH,
					MARK_WIDTH + MARK_OUTLINE, near))
			color = color.lerp(MARK_TONES[0].lerp(MARK_TONES[1], y / float(CHECK_SIZE)),
					1.0 - smoothstep(MARK_WIDTH - 1.0, MARK_WIDTH + 1.0, near))
			if disabled:
				var grey := color.get_luminance()
				color = Color(color.lerp(Color(grey, grey, grey), 0.6) * 0.6, color.a)
			out.set_pixel(x, y, color)
	return out


func _save_surfaces() -> bool:
	var stone := Image.load_from_file(ProjectSettings.globalize_path(STONE))
	if stone == null or stone.is_empty():
		push_error("button_frames: '%s' nicht lesbar" % STONE)
		return false
	stone.convert(Image.FORMAT_RGB8)
	var gold := stone.duplicate() as Image
	for y in gold.get_height():
		for x in gold.get_width():
			var light := stone.get_pixel(x, y).get_luminance()
			var tone := GOLD_TONES[0].lerp(GOLD_TONES[1], light / STONE_MID)
			if light > STONE_MID:
				tone = GOLD_TONES[1].lerp(GOLD_TONES[2],
						minf((light - STONE_MID) / (STONE_CRACK - STONE_MID), 1.0))
			gold.set_pixel(x, y, tone)
	var ok := true
	for entry: Array in [["surface_steel", stone], ["surface_gold", gold]]:
		var err := (entry[1] as Image).save_webp(ProjectSettings.globalize_path(
				OUT_DIR.path_join(str(entry[0]) + ".webp")), true, WEBP_QUALITY)
		print("button_frames: %s %s" % [entry[0], error_string(err)])
		ok = ok and err == OK
	return ok


func _save_cracks() -> bool:
	var sources: Array[Image] = []
	var regions: Array[Rect2] = []
	var kinds := PackedInt32Array()
	var size := Vector2i.ZERO
	for number: int in CRACK_ORDER:
		var img := Image.load_from_file(ProjectSettings.globalize_path(CRACKS % number))
		if img == null or img.is_empty():
			push_error("button_frames: '%s' nicht lesbar" % (CRACKS % number))
			return false
		sources.append(img)
		regions.append(Rect2(0, size.y, img.get_width(), img.get_height()))
		kinds.append(CRACK_KINDS.get(number, CrackSet.Kind.FREE))
		size = Vector2i(maxi(size.x, img.get_width()), size.y + img.get_height() + CRACK_GAP)
	var ok := true
	for set_name: String in CRACK_TONES:
		var dark: Color = CRACK_TONES[set_name][0]
		var light: Color = CRACK_TONES[set_name][1]
		var atlas := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		atlas.fill(Color(dark, 0.0))
		for i in sources.size():
			for y in sources[i].get_height():
				for x in sources[i].get_width():
					var offset := sources[i].get_pixel(x, y).get_luminance() * 2.0 - 1.0
					var alpha := clampf((absf(offset) - CRACK_NOISE) / (1.0 - CRACK_NOISE), 0.0, 1.0)
					if alpha > 0.0:
						atlas.set_pixel(x, y + int(regions[i].position.y),
								Color(light if offset > 0.0 else dark, alpha))
		var path := OUT_DIR.path_join(set_name + ".webp")
		var err := atlas.save_webp(ProjectSettings.globalize_path(path), false)
		if err == OK and ResourceLoader.exists(path):
			var cracks := CrackSet.new()
			cracks.texture = load(path)
			cracks.regions = regions
			cracks.kinds = kinds
			err = ResourceSaver.save(cracks, OUT_DIR.path_join(set_name + ".tres"))
		elif err == OK:
			print("button_frames: %s ist neu, nach --import noch einmal starten" % path)
		print("button_frames: %s %s" % [set_name, error_string(err)])
		ok = ok and err == OK
	return ok


func _frame(src: Image, glow: Color) -> Image:
	var rows: Array[Color] = []
	for y in src.get_height():
		rows.append(_mean(src, Rect2i(EDGE_X.x, y, EDGE_X.y - EDGE_X.x, 1)))
	var cols: Array[Color] = []
	for x in src.get_width():
		cols.append(_mean(src, Rect2i(x, EDGE_Y.x, 1, EDGE_Y.y - EDGE_Y.x)))
	var out := _canvas()
	for y in out.get_height():
		for x in out.get_width():
			# Anteil der Ecke: 1 im Eck, 0 am Übergang zur Kante und dahinter.
			var corner_x := clampf((SLICE_X - _from_side(x, out.get_width())) / EDGE_BLEND, 0.0, 1.0)
			var corner_y := clampf(maxf(SLICE_TOP - y, y - (out.get_height() - 1 - SLICE_BOTTOM))
					/ EDGE_BLEND, 0.0, 1.0)
			var corner := Vector2(_source_point(x, y, src.get_size()))
			var sum := Vector4.ZERO
			for i in SAMPLES * SAMPLES:
				@warning_ignore("integer_division")
				var part := Vector2(i % SAMPLES, i / SAMPLES)
				var at := _unwarp(corner + (part + Vector2(0.5, 0.5)) / SAMPLES - Vector2(0.5, 0.5))
				var color := _sample(src, at)
				color = _between(cols, at.x).lerp(color, corner_y)
				color = _between(rows, at.y).lerp(color, corner_x)
				sum += Vector4(color.r * color.a, color.g * color.a, color.b * color.a, color.a)
			var mixed := Color(0, 0, 0, 0)
			if sum.w > 0.0:
				mixed = Color(sum.x / sum.w, sum.y / sum.w, sum.z / sum.w, sum.w / (SAMPLES * SAMPLES))
			var depth := _depth(corner, OUTER) - RIM
			if depth > FILL_BLEND.x:
				var inner := Color(glow, glow.a * (1.0 - smoothstep(FILL_BLEND.x, SHADE_DEPTH, depth)))
				mixed = mixed.lerp(inner, smoothstep(FILL_BLEND.x, FILL_BLEND.y, depth))
			out.set_pixel(x, y, mixed)
	return out


## Der Punkt im Quellbild zu einem Punkt des Rahmens mit überall gleicher Dicke `RIM`.
## Jede der acht Kanten wird quer gestaucht, die Fugen laufen von Ecke zu Ecke. `target` ist
## die Außenkante im Ergebnis, `mirror` die Summe zweier gespiegelter x-Werte.
func _unwarp(at: Vector2, target: Dictionary = OUTER, mirror := MIRROR_X) -> Vector2:
	var mirrored := at.x > mirror * 0.5
	var p := Vector2(mirror - at.x if mirrored else at.x, at.y)
	var depth := _depth(p, target)
	var want := _seams(target, depth)
	var have: Array[Vector2] = []
	var outer := _seams(OUTER, 0.0)
	var edge := _seams(target, 0.0)
	var inner := _seams(INNER, 0.0)
	var rim := _seams(target, RIM)
	for i in 4:
		if depth <= 0.0:
			have.append(outer[i] + want[i] - edge[i])
		elif depth < RIM:
			have.append(outer[i].lerp(inner[i], depth / RIM))
		else:
			have.append(inner[i] + want[i] - rim[i])
	# Fugen: 0 links/Schräge oben, 1 Schräge/oben, 2 links/Schräge unten, 3 Schräge/unten.
	var low: bool = p.y > (target["top"] + target["bottom"]) * 0.5
	var side := 2 if low else 0
	var flat := side + 1
	var found: Vector2
	if is_equal_approx(p.x - target["left"], depth):
		found = p + have[side] - want[side]
	elif is_equal_approx(target["bottom"] - p.y if low else p.y - target["top"], depth):
		found = p + have[flat] - want[flat]
	else:
		var along := want[flat] - want[side]
		found = have[side].lerp(have[flat], (p - want[side]).dot(along) / along.length_squared())
	return Vector2(MIRROR_X - found.x if mirrored else found.x, found.y)


## Die vier Ecken der linken Hälfte des Achtecks, `depth` nach innen versetzt.
func _seams(edge: Dictionary, depth: float) -> Array[Vector2]:
	var left: float = edge["left"] + depth
	var top: float = edge["top"] + depth
	var bottom: float = edge["bottom"] - depth
	var tl: float = edge["tl"] + depth * sqrt(2.0)
	var bl: float = edge["bl"] - depth * sqrt(2.0)
	return [Vector2(left, tl - left), Vector2(tl - top, top), Vector2(left, bl + left),
		Vector2(bottom - bl, bottom)]


func _sample(img: Image, at: Vector2) -> Color:
	var base := at.floor()
	var part := at - base
	var rows: Array[Color] = []
	for dy in 2:
		var y := clampi(int(base.y) + dy, 0, img.get_height() - 1)
		rows.append(img.get_pixel(clampi(int(base.x), 0, img.get_width() - 1), y).lerp(
				img.get_pixel(clampi(int(base.x) + 1, 0, img.get_width() - 1), y), part.x))
	return rows[0].lerp(rows[1], part.y)


func _between(line: Array[Color], at: float) -> Color:
	var base := floori(at)
	return line[clampi(base, 0, line.size() - 1)].lerp(line[clampi(base + 1, 0, line.size() - 1)],
			at - base)


func _focus() -> Image:
	var out := _canvas()
	var size := Vector2i(roundi(MIRROR_X) + 1, 192)
	for y in out.get_height():
		for x in out.get_width():
			var outside := -_depth(_source_point(x, y, size), OUTER)
			var alpha := smoothstep(FOCUS_BAND.x - FOCUS_SOFT, FOCUS_BAND.x, outside) \
					* (1.0 - smoothstep(FOCUS_BAND.y, FOCUS_BAND.y + FOCUS_SOFT, outside))
			out.set_pixel(x, y, Color(FOCUS_COLOR, alpha))
	return out


func _canvas() -> Image:
	return Image.create_empty(2 * SLICE_X + MIDDLE, SLICE_TOP + SLICE_BOTTOM + MIDDLE, false,
			Image.FORMAT_RGBA8)


func _from_side(x: int, width: int) -> int:
	return mini(x, width - 1 - x)


## Der Punkt im Quellbild zu einem Punkt des Ergebnisses; das Mittelstück liegt auf dem
## ersten Punkt hinter der Ecke.
func _source_point(x: int, y: int, src: Vector2i) -> Vector2i:
	var at := Vector2i(x, y)
	if x >= SLICE_X + MIDDLE:
		at.x = src.x - (2 * SLICE_X + MIDDLE - x)
	elif x >= SLICE_X:
		at.x = SLICE_X
	if y >= SLICE_TOP + MIDDLE:
		at.y = src.y - (SLICE_TOP + SLICE_BOTTOM + MIDDLE - y)
	elif y >= SLICE_TOP:
		at.y = SLICE_TOP
	return at


## Abstand eines Punkts nach innen von den Kanten eines Achtecks; außerhalb negativ.
func _depth(at: Vector2, edge: Dictionary) -> float:
	var x := minf(at.x, MIRROR_X - at.x)
	var y := float(at.y)
	return minf(minf(minf(x - edge["left"], y - edge["top"]), edge["bottom"] - y),
			minf(x + y - edge["tl"], edge["bl"] + x - y) / sqrt(2.0))


func _mean(img: Image, area: Rect2i) -> Color:
	var sum := Vector4.ZERO
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := img.get_pixel(x, y)
			sum += Vector4(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
	if sum.w <= 0.0:
		return Color(0, 0, 0, 0)
	return Color(sum.x / sum.w, sum.y / sum.w, sum.z / sum.w, sum.w / area.get_area())
