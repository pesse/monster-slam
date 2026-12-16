@tool
class_name FrameStyle
extends StyleBox
## 9-Slice-Rahmen, der Ecken und Kanten mit `scale` verkleinert und erst dann das Mittelstück
## streckt (`assets/ui/gameplay/`, README „Skalierung“). `content_margin_*` in Bildschirmpixeln.

@export var texture: Texture2D:
	set(value):
		texture = value
		emit_changed()
## Slice-Ränder in Texturpixeln, wie `slice_ltrb` in `assets/ui/gameplay/manifest.json`.
@export var slice_left := 0.0:
	set(value):
		slice_left = value
		emit_changed()
@export var slice_top := 0.0:
	set(value):
		slice_top = value
		emit_changed()
@export var slice_right := 0.0:
	set(value):
		slice_right = value
		emit_changed()
@export var slice_bottom := 0.0:
	set(value):
		slice_bottom = value
		emit_changed()
## Bildschirmpixel je Texturpixel für Ecken und Kanten.
@export var scale := 1.0:
	set(value):
		scale = value
		emit_changed()
@export var modulate := Color.WHITE:
	set(value):
		modulate = value
		emit_changed()
## Fläche hinter einem Rahmen mit leerer Mitte, `fill_inset` Texturpixel vom Rand eingerückt.
## Bei Alpha 0 wird nichts gezeichnet.
@export var fill := Color(0, 0, 0, 0):
	set(value):
		fill = value
		emit_changed()
@export var fill_inset := 0.0:
	set(value):
		fill_inset = value
		emit_changed()
## Kachel unter dem Rahmen, ungestreckt im Maßstab `scale`,
## `surface_inset` Texturpixel vom Rand eingerückt. Der Rahmen braucht dafür eine durchsichtige Mitte.
@export var surface: Texture2D:
	set(value):
		surface = value
		emit_changed()
@export var surface_inset := Vector2.ZERO:
	set(value):
		surface_inset = value
		emit_changed()
## So weit (Texturpixel) sind die Ecken von `fill` und `surface` schräg abgeschnitten.
@export var surface_chamfer := 0.0:
	set(value):
		surface_chamfer = value
		emit_changed()
## Risse über der Kachel. Ausschnitt, Motiv, Stelle und Spiegelung hängen am Platz des Knotens.
@export var cracks: CrackSet:
	set(value):
		cracks = value
		emit_changed()
## Deckkraft der Risse.
@export_range(0.0, 1.0) var crack_strength := 1.0:
	set(value):
		crack_strength = value
		emit_changed()
## Das Mittelstück einer Kante nicht stauchen, sondern nur so viel aus seiner Mitte nehmen,
## wie hineinpasst. Für Rahmen, die kürzer sind als ihre Grafik.
@export var crop_middle := false:
	set(value):
		crop_middle = value
		emit_changed()

## Offene Seiten für Glieder einer Leiste: keine Ecken, stattdessen eine Fuge zum Nachbarn.
@export var open_left := false:
	set(value):
		open_left = value
		emit_changed()
@export var open_right := false:
	set(value):
		open_right = value
		emit_changed()
## Die Fuge ist der senkrechte Rand ohne seine äußeren `seam_from` Texturpixel; oben und unten
## beginnt sie `seam_inset` Texturpixel vom Rand.
@export var seam_from := 9.0:
	set(value):
		seam_from = value
		emit_changed()
@export var seam_inset := 14.5:
	set(value):
		seam_inset = value
		emit_changed()

## Jeder wievielte Platz ohne Riss bleibt.
const CRACK_PAUSE := 6
## Schmalere Flächen (Texturpixel) bekommen keinen Riss.
const CRACK_MIN_WIDTH := 100.0
## Größe eines Motivs gegenüber dem Atlas (von, bis).
const CRACK_ZOOM := Vector2(0.8, 1.1)
## Kürzer (Texturpixel) wird ein Motiv nicht gezeichnet, sonst verschwindet es unter der Schrift.
const CRACK_MIN_LENGTH := 260.0
## So weit darf ein durchgehender Riss höchstens vergrößert werden.
const CRACK_ZOOM_MAX := 1.3
## Mitte eines Risses als Anteil der Breite (von, bis).
const CRACK_SPREAD := Vector2(0.1, 0.9)
## Abstand eines freien Risses von der Zeilenmitte als Anteil der Höhe (von, bis), damit er
## die Schrift nicht durchstreicht.
const CRACK_ASIDE := Vector2(0.2, 0.3)
const GOLDEN := 0.618034


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if texture == null:
		return
	var tex := texture.get_size()
	# Schmaler als beide Ecken: die Ecken schrumpfen weiter, statt zu überlappen.
	var s := scale
	var left := 0.0 if open_left else slice_left
	var right := 0.0 if open_right else slice_right
	if left + right > 0.0:
		s = minf(s, rect.size.x / (left + right))
	if slice_top + slice_bottom > 0.0:
		s = minf(s, rect.size.y / (slice_top + slice_bottom))
	var src_x := [slice_left - left, slice_left, tex.x - slice_right, tex.x - slice_right + right]
	var src_y := [0.0, slice_top, tex.y - slice_bottom, tex.y]
	var dst_x := [rect.position.x, rect.position.x + left * s, rect.end.x - right * s, rect.end.x]
	var dst_y := [rect.position.y, rect.position.y + slice_top * s,
			rect.end.y - slice_bottom * s, rect.end.y]
	# Das Mittelstück je Achse: ganz (gestreckt oder gestaucht) oder ausgeschnitten.
	var mid_x := _middle(src_x, dst_x, s)
	var mid_y := _middle(src_y, dst_y, s)
	if fill.a > 0.0:
		var inside := rect.grow(-fill_inset * s)
		if surface_chamfer > 0.0:
			RenderingServer.canvas_item_add_polygon(to_canvas_item, _outline(inside),
					PackedColorArray([fill]))
		else:
			RenderingServer.canvas_item_add_rect(to_canvas_item, inside, fill)
	if surface != null:
		var area := rect.grow_individual(0.0 if open_left else -surface_inset.x * s,
				-surface_inset.y * s, 0.0 if open_right else -surface_inset.x * s,
				-surface_inset.y * s)
		var slot := slot_for(get_current_item_drawn())
		_draw_surface(to_canvas_item, area, slot)
		_draw_crack(to_canvas_item, area, slot)
	var rid := texture.get_rid()
	for i in 3:
		for j in 3:
			var sx: Vector2 = mid_x if i == 1 else Vector2(src_x[i], src_x[i + 1])
			var sy: Vector2 = mid_y if j == 1 else Vector2(src_y[j], src_y[j + 1])
			var src := Rect2(sx.x, sy.x, sx.y - sx.x, sy.y - sy.x)
			var dst := Rect2(dst_x[i], dst_y[j], dst_x[i + 1] - dst_x[i], dst_y[j + 1] - dst_y[j])
			if src.size.x <= 0.0 or src.size.y <= 0.0 or dst.size.x <= 0.0 or dst.size.y <= 0.0:
				continue
			RenderingServer.canvas_item_add_texture_rect_region(
					to_canvas_item, dst, rid, src, modulate)
	var seam := Rect2(0.0, slice_top, slice_left - seam_from, tex.y - slice_top - slice_bottom)
	var place := Rect2(rect.position.x, rect.position.y + seam_inset * s,
			minf(seam.size.x * s, rect.size.x), rect.size.y - 2.0 * seam_inset * s)
	seam.size.x = place.size.x / s
	if open_left:
		seam.position.x = seam_from
		RenderingServer.canvas_item_add_texture_rect_region(to_canvas_item, place, rid, seam, modulate)
	if open_right:
		seam.position.x = tex.x - seam_from - seam.size.x
		place.position.x = rect.end.x - place.size.x
		RenderingServer.canvas_item_add_texture_rect_region(to_canvas_item, place, rid, seam, modulate)


func _draw_surface(to_canvas_item: RID, area: Rect2, slot: int) -> void:
	var tile := surface.get_size()
	if not area.has_area() or tile.x < 1.0 or tile.y < 1.0 or scale <= 0.0:
		return
	var need := area.size / scale
	var rng := _rng(slot)
	var start := Vector2(rng.randi_range(0, int(tile.x) - 1), rng.randi_range(0, int(tile.y) - 1))
	var flip_x := rng.randf() < 0.5
	var flip_y := rng.randf() < 0.5
	var y := 0.0
	while y < need.y:
		var from_y := fposmod(start.y + y, tile.y)
		var height := minf(tile.y - from_y, need.y - y)
		var x := 0.0
		while x < need.x:
			var from_x := fposmod(start.x + x, tile.x)
			var width := minf(tile.x - from_x, need.x - x)
			_add_clipped(to_canvas_item, area,
					Rect2(area.position + Vector2(x, y) * scale, Vector2(width, height) * scale),
					surface, _mirrored(Rect2(from_x, from_y, width, height),
							Rect2(Vector2.ZERO, tile), flip_x, flip_y), modulate)
			x += width
		y += height


func _draw_crack(to_canvas_item: RID, area: Rect2, slot: int) -> void:
	if scale <= 0.0 or crack_strength <= 0.0:
		return
	var need := area.size / scale
	var crack := crack_for(slot, need)
	if crack.is_empty():
		return
	var place: Rect2 = crack.rect
	var region: Rect2 = cracks.regions[crack.motif]
	var zoom := place.size.x / region.size.x
	var shown := place.intersection(Rect2(Vector2.ZERO, need))
	if not shown.has_area():
		return
	var src := Rect2(region.position + (shown.position - place.position) / zoom, shown.size / zoom)
	_add_clipped(to_canvas_item, area,
			Rect2(area.position + shown.position * scale, shown.size * scale), cracks.texture, _mirrored(src, region, crack.flip_x, crack.flip_y),
			Color(modulate, modulate.a * crack_strength))


## Zeichnet `src` aus `image` nach `dst`, soweit es in `area` mit abgeschnittenen Ecken liegt.
func _add_clipped(to_canvas_item: RID, area: Rect2, dst: Rect2, image: Texture2D, src: Rect2,
		color: Color) -> void:
	var cut := _cut(area)
	if cut <= 0.0 or area.grow(-cut).encloses(dst):
		RenderingServer.canvas_item_add_texture_rect_region(to_canvas_item, dst, image.get_rid(),
				src, color)
		return
	var corners := PackedVector2Array([dst.position, Vector2(dst.end.x, dst.position.y), dst.end,
		Vector2(dst.position.x, dst.end.y)])
	# Bei gespiegeltem `src` ist die Größe negativ, die Position bleibt die linke obere Ecke.
	var from := src.position - Vector2(minf(src.size.x, 0.0), minf(src.size.y, 0.0))
	for shape: PackedVector2Array in Geometry2D.intersect_polygons(corners, _outline(area)):
		var uvs := PackedVector2Array()
		for point in shape:
			uvs.append((from + (point - dst.position) / dst.size * src.size) / image.get_size())
		RenderingServer.canvas_item_add_polygon(to_canvas_item, shape, PackedColorArray([color]),
				uvs, image.get_rid())


func _cut(area: Rect2) -> float:
	return minf(surface_chamfer * scale, minf(area.size.x, area.size.y) * 0.5)


## `area` mit schräg abgeschnittenen Ecken an den geschlossenen Seiten.
func _outline(area: Rect2) -> PackedVector2Array:
	var cut := _cut(area)
	var a := area.position
	var b := area.end
	var points := PackedVector2Array()
	if open_left:
		points.append(a)
	else:
		points.append_array([Vector2(a.x, a.y + cut), Vector2(a.x + cut, a.y)])
	if open_right:
		points.append_array([Vector2(b.x, a.y), b])
	else:
		points.append_array([Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut),
			Vector2(b.x, b.y - cut), Vector2(b.x - cut, b.y)])
	if open_left:
		points.append(Vector2(a.x, b.y))
	else:
		points.append_array([Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut)])
	return points


## Der Riss eines Platzes auf einer Fläche von `size` Texturpixeln: `motif` (Index in
## `cracks.regions`), `rect` (Lage in der Fläche, darf überstehen), `flip_x`, `flip_y`.
## Leer, wenn der Platz keinen bekommt.
func crack_for(slot: int, size: Vector2) -> Dictionary:
	if cracks == null or cracks.texture == null or slot % CRACK_PAUSE == CRACK_PAUSE - 1 \
			or size.x < CRACK_MIN_WIDTH or size.y <= 0.0:
		return {}
	var fitting: Array[int] = []
	for i in cracks.regions.size():
		if cracks.kinds[i] != CrackSet.Kind.THROUGH \
				or size.y <= cracks.regions[i].size.y * CRACK_ZOOM_MAX:
			fitting.append(i)
	if fitting.is_empty():
		return {}
	var motif := fitting[slot % fitting.size()]
	var kind := cracks.kinds[motif]
	var source := cracks.regions[motif].size
	var rng := _rng(slot + 1)
	var zoom := rng.randf_range(CRACK_ZOOM.x, CRACK_ZOOM.y)
	if kind == CrackSet.Kind.THROUGH:
		zoom = maxf(zoom, size.y / source.y)
	else:
		zoom = maxf(zoom, minf(CRACK_MIN_LENGTH, size.x * 0.6) / source.x)
	var extent := source * zoom
	var flip_x := rng.randf() < 0.5
	var flip_y := rng.randf() < 0.5
	var center := Vector2(size.x * lerpf(CRACK_SPREAD.x, CRACK_SPREAD.y, fposmod(slot * GOLDEN, 1.0)),
			size.y * 0.5)
	if kind == CrackSet.Kind.EDGE:
		center.y = size.y - extent.y * 0.5 if flip_y else extent.y * 0.5
		center.x = clampf(center.x, minf(extent.x, size.x) * 0.5, size.x - minf(extent.x, size.x) * 0.5)
	elif kind == CrackSet.Kind.FREE:
		var aside := rng.randf_range(CRACK_ASIDE.x, CRACK_ASIDE.y)
		center.y += size.y * (aside if rng.randf() < 0.5 else -aside)
	var at := center - extent * 0.5
	return {"motif": motif, "rect": Rect2(at, extent), "flip_x": flip_x, "flip_y": flip_y}


## Nummer des Platzes im Baum; Geschwister haben aufeinanderfolgende.
func slot_for(item: CanvasItem) -> int:
	if item == null or not item.is_inside_tree() or item.get_parent() == null:
		return 0
	return str(item.get_parent().get_path()).hash() + item.get_index()


func _rng(slot: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(slot)
	return rng


## `part` innerhalb von `whole` gespiegelt; die negative Größe dreht den Inhalt um.
func _mirrored(part: Rect2, whole: Rect2, flip_x: bool, flip_y: bool) -> Rect2:
	if flip_x:
		part.position.x = whole.position.x + whole.end.x - part.end.x
		part.size.x = -part.size.x
	if flip_y:
		part.position.y = whole.position.y + whole.end.y - part.position.y - part.size.y
		part.size.y = -part.size.y
	return part


## Anfang und Ende des Mittelstücks in der Quelle. Mit `crop_middle` und einem Ziel, das
## bei `s` weniger braucht, als da ist, nur so viel um die Mitte herum — die Ecken bleiben.
func _middle(src: Array, dst: Array, s: float) -> Vector2:
	var whole := Vector2(src[1], src[2])
	if not crop_middle:
		return whole
	var need: float = (dst[2] - dst[1]) / s
	if need <= 0.0 or need >= whole.y - whole.x:
		return whole
	var mid := (whole.x + whole.y) * 0.5
	return Vector2(mid - need * 0.5, mid + need * 0.5)
