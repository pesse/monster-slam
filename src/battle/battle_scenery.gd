class_name BattleScenery
extends RefCounted
## Die Landschaft des Kampfs: Boden, Streudeko, Umland, Bewuchs, Wind und Luftteilchen, in
## den Koordinaten des Wellenkampfs (Festungsfront GOAL_Z, Spawn SPAWN_Z). Der Ausschnitt
## richtet sich nach der Iso-Kamera (`setup_view`); Wellenkampf und Wehrgang bauen dieselbe.

const GOAL_Z := 16.5          # Festungsfront (Monster-Ziel)
const SPAWN_Z := -24.0        # Spawn am hinteren Ende der Bahn (längerer Anmarsch)
## Bildmitte auf der Bahn (z); der Boden richtet sich danach. Eingestellt in battle_theme_lab.
const VIEW_CENTER_Z := -3.5
## Wackeln der Kamera (3D-Einheiten).
const SHAKE_MAGNITUDE := 0.35

## Freie Plätze (x, z, Radius in m): dort steht keine Deko.
var clear_spots: Array[Vector3] = []
## Plätze (x, z, Radius in m) ohne Bäume und Landmarken; Niedriges darf dort stehen.
var sight_spots: Array[Vector3] = []
## Wie weit die Festung nach +x versetzt stehen kann (m); so weit bleibt auch dahinter frei.
var fortress_shift := 0.0

var _rng: RandomNumberGenerator
var _camera: Camera3D
var _root: Node3D
var _ground: MeshInstance3D
var _decor: Node3D
## Kameragröße (m), für die gebaut wurde.
var _built_size := 0.0
## Was `add_air` gebaut hat, und womit; für den Umbau bei neuer Grafikstufe.
var _air: Array[Node] = []
var _air_args: Array = []


## `camera` ist die eingerichtete Iso-Kamera (`setup_view`); gebaut wird erst mit `build`.
func _init(root: Node3D, ground: MeshInstance3D, camera: Camera3D, theme_: BattleTheme,
		rng: RandomNumberGenerator) -> void:
	_root = root
	_ground = ground
	_camera = camera
	theme = theme_
	_rng = rng
	EventBus.graphics_quality_changed.connect(_on_quality_changed)


## Baut Boden, Deko und Wind unter der Wurzel.
func build() -> void:
	_built_size = _camera.size
	_setup_ground(_ground)
	_decorate()
	_root.add_child(Wind.new())


## Laub, Blüten und Steppenläufer für die Fläche `area`; `first_person` sagt, ob die
## Ich-Sicht gilt (dann zählt die Fläche, nicht der Ausschnitt).
func add_air(area: Rect2, first_person: Callable) -> void:
	_air_args = [area, first_person]
	if not GraphicsQuality.particles():
		return
	var air := AmbientParticles.build(theme.particles, area, leaf_crowns)
	if air != null:
		_root.add_child(air)
		_air.append(air)
	var petals := AmbientParticles.blossoms(blossom_crowns)
	if petals != null:
		_root.add_child(petals)
		_air.append(petals)
	if theme.tumbleweeds:
		var weeds := Tumbleweeds.make(area, ground_y, cover_site().keep_out, _rng.randi())
		weeds.on_screen = func(x: float, z: float) -> bool:
			return bool(first_person.call()) or tile_on_screen(_camera, x, z)
		_root.add_child(weeds)
		_air.append(weeds)


## Zieht Boden, Bewuchs, Feuerlicht und Luftteilchen der stehenden Landschaft nach.
func _on_quality_changed() -> void:
	if not is_instance_valid(_root) or _decor == null:
		return
	dress_ground(_ground, theme, path)
	var view_size := _camera.size
	_camera.size = _built_size
	GroundCover.regrow_tufts(_decor, theme, cover_site(), GraphicsQuality.cover(), _rng)
	_camera.size = view_size
	Fire.relight(_decor, GraphicsQuality.fire_lights())
	for node in _air:
		if is_instance_valid(node):
			node.queue_free()
	_air.clear()
	if not _air_args.is_empty():
		add_air(_air_args[0], _air_args[1])


## Grasbüschel um `factor` skalieren (Ich-Sicht: GRASS_SCALE_FIRST_PERSON, zurück: Kehrwert).
func scale_grass(factor: float) -> void:
	for tuft in grass:
		if is_instance_valid(tuft):
			tuft.scale *= factor



## Rasterweite (m).
const TERRAIN_STEP := 1.5
## Abstand vom Innenfeld (m), ab dem die Hügel nicht weiter wachsen, und ihr Höhenfaktor.
const TERRAIN_EDGE_MAX := 8.0
const TERRAIN_HEIGHT_SCALE := 0.6
const TERRAIN_HEIGHT_MAX := TERRAIN_EDGE_MAX * TERRAIN_HEIGHT_SCALE
## Breitestes Seitenverhältnis, für das der Boden reicht (`keep_aspect` hält die Höhe).
const VIEW_MAX_ASPECT := 2.4
## Zugabe in Bildeinheiten beim Aussortieren unsichtbarer Kacheln, für Hügelhöhe und
## Wackeln (SHAKE_MAGNITUDE).
const VIEW_MARGIN := TERRAIN_HEIGHT_MAX + SHAKE_MAGNITUDE

var noise: FastNoiseLite
## Farben von Boden und Licht für die Unit des Laufs.
var theme: BattleTheme
## Der Weg zum Tor; die Streudeko hält ihn frei.
var path: BattlePath
## Fußpunkte der gestreuten Bäume, für die Sträucher darum (GroundCover).
var tree_feet: Array[Vector3] = []
## Wie viele Feuer der Deko noch ein Licht bekommen.
var _fire_lights := GraphicsQuality.fire_lights()
## Kronen der Laubbäume darunter, aus denen das Laub fällt (AmbientParticles).
## Die Grasbüschel der Streudeko; die Ich-Sicht macht sie kleiner (`scale_grass`).
var grass: Array[Node3D] = []
var leaf_crowns: Array[AABB] = []
var blossom_crowns: Array[AABB] = []

func _setup_ground(ground: MeshInstance3D) -> void:
	noise = terrain_noise(_rng.randi())
	path = BattlePath.make(theme.path, GOAL_Z, _rng)
	ground.mesh = build_terrain(_camera, noise, theme)
	dress_ground(ground, theme, path)


## Material und Schatten des Bodens. Er wirft keinen Schatten, so reicht ein kleiner Bias.
static func dress_ground(ground: MeshInstance3D, theme: BattleTheme, path: BattlePath = null,
		quality := GraphicsQuality.level()) -> void:
	ground.material_override = theme.ground_material(path)
	if not GraphicsQuality.clouds(quality):
		(ground.material_override as ShaderMaterial).set_shader_parameter("clouds", 0.0)
	if not GraphicsQuality.patches(quality):
		(ground.material_override as ShaderMaterial).set_shader_parameter("patch_amount", 0.0)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Das Rauschen des Terrains, für Boden, Streudeko und Tests dasselbe.
static func terrain_noise(seed_value: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.06
	return noise


## Baut den sichtbaren Boden für diese Kamera. Ohne Thema gilt die Vorgabe von BattleTheme.
static func build_terrain(camera: Camera3D, noise: FastNoiseLite, theme: BattleTheme = null) -> ArrayMesh:
	if theme == null:
		theme = BattleTheme.new()
	var area := visible_ground_area(camera)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := area.position.x
	while x < area.end.x - 0.001:
		var z := area.position.y
		while z < area.end.y - 0.001:
			# Das Sichtfeld ist eine Raute im x/z-Raster (45° Gierwinkel).
			if tile_on_screen(camera, x, z):
				var a := _terrain_point(x, z, noise)
				var b := _terrain_point(x, z + TERRAIN_STEP, noise)
				var c := _terrain_point(x + TERRAIN_STEP, z + TERRAIN_STEP, noise)
				var d := _terrain_point(x + TERRAIN_STEP, z, noise)
				# Im Uhrzeigersinn von oben, Godots Vorderseite; sonst zeigte die Normale nach unten.
				_add_terrain_tri(st, noise, theme, a, c, b)
				_add_terrain_tri(st, noise, theme, a, d, c)
			z += TERRAIN_STEP
		x += TERRAIN_STEP
	return st.commit()


## x/z-Bereich, in dem der Boden im Bild liegen kann: Bildecken auf y=0 geschnitten, aufs
## Kachelraster gerundet. Braucht eine eingerichtete Kamera (`setup_view`).
static func visible_ground_area(camera: Camera3D) -> Rect2:
	var basis := camera.global_transform.basis
	var origin := camera.global_position
	var forward := -basis.z
	var half_h := camera.size * 0.5 + VIEW_MARGIN
	var half_w := half_h * VIEW_MAX_ASPECT
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for su: float in [-1.0, 1.0]:
		for sv: float in [-1.0, 1.0]:
			var corner := origin + basis.x * (su * half_w) + basis.y * (sv * half_h)
			# Die Kamera blickt nach unten (forward.y < 0), also trifft jede Ecke die Ebene.
			var hit := corner + forward * (corner.y / -forward.y)
			lo = lo.min(Vector2(hit.x, hit.z))
			hi = hi.max(Vector2(hit.x, hit.z))
	lo = (lo / TERRAIN_STEP).floor() * TERRAIN_STEP
	hi = (hi / TERRAIN_STEP).ceil() * TERRAIN_STEP
	return Rect2(lo, hi - lo)


## Liegt die Kachel mit der Ecke (x,z) im Bild? Nicht über `unproject_position`, das rechnet
## die Fenstergröße ein.
static func tile_on_screen(camera: Camera3D, x: float, z: float) -> bool:
	var basis := camera.global_transform.basis
	var origin := camera.global_position
	var half_h := camera.size * 0.5 + VIEW_MARGIN
	var half_w := half_h * VIEW_MAX_ASPECT
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for cx: float in [x, x + TERRAIN_STEP]:
		for cz: float in [z, z + TERRAIN_STEP]:
			var r := Vector3(cx, 0.0, cz) - origin
			lo = lo.min(Vector2(r.dot(basis.x), r.dot(basis.y)))
			hi = hi.max(Vector2(r.dot(basis.x), r.dot(basis.y)))
	return hi.x >= -half_w and lo.x <= half_w and hi.y >= -half_h and lo.y <= half_h


static func _terrain_point(x: float, z: float, noise: FastNoiseLite) -> Vector3:
	return Vector3(x, terrain_height(x, z, noise), z)


## Halbe Breite des flachen Bodens (m).
const FLAT_HALF_X := 9.0 * FORTRESS_GROW


## Rückweichen des Hügelfußes (m, höchstens) und Frequenz seiner Bögen (1/m).
const TERRAIN_FOOT_SHIFT := 6.0
const TERRAIN_FOOT_WAVE := 0.045


static func terrain_height(x: float, z: float, noise: FastNoiseLite) -> float:
	# Innenfeld flach (so breit wie die Festung, bis hinter den Spawn), außen Hügel. Der Fuß
	# weicht nur nach außen zurück; hinter dem Spawn zählt der Abstand zur Ecke (rund).
	# Die Versätze 200/400 entkoppeln die Rauschproben der Kanten.
	var ex := absf(x) - FLAT_HALF_X - _foot_shift(z * signf(x) + 200.0, noise)
	var ez := -z + SPAWN_Z - _foot_shift(x + 400.0, noise)
	var edge := Vector2(maxf(ex, 0.0), maxf(ez, 0.0)).length() if ex > 0.0 and ez > 0.0 \
			else maxf(ex, ez)
	if edge <= 0.0:
		return 0.0
	var n := noise.get_noise_2d(x, z) * 0.5 + 0.5
	return clampf(edge, 0.0, TERRAIN_EDGE_MAX) * (0.3 + 0.7 * n) * TERRAIN_HEIGHT_SCALE


## Rückweichen des Hügelfußes an der Stelle `t` längs seiner Kante, 0 bis TERRAIN_FOOT_SHIFT.
static func _foot_shift(t: float, noise: FastNoiseLite) -> float:
	var n := noise.get_noise_2d(t * TERRAIN_FOOT_WAVE / noise.frequency, 777.0) * 0.5 + 0.5
	return TERRAIN_FOOT_SHIFT * smoothstep(0.2, 0.8, n)


static func _add_terrain_tri(st: SurfaceTool, noise: FastNoiseLite, theme: BattleTheme, a: Vector3, b: Vector3, c: Vector3) -> void:
	# Farbe und Normale je Ecke aus der Funktion, damit Nachbardreiecke sie teilen.
	for v: Vector3 in [a, b, c]:
		st.set_color(_terrain_color(v, noise, theme))
		st.set_normal(terrain_normal(v.x, v.z, noise))
		st.add_vertex(v)


static func _terrain_color(p: Vector3, noise: FastNoiseLite, theme: BattleTheme) -> Color:
	return theme.ground_color(BattleTheme.ground_t(noise, p.x, p.z), p.y)


## Normale der Höhenfunktion bei (x,z), über zentrale Differenzen.
static func terrain_normal(x: float, z: float, noise: FastNoiseLite) -> Vector3:
	var e := TERRAIN_STEP * 0.5
	var dx := terrain_height(x + e, z, noise) - terrain_height(x - e, z, noise)
	var dz := terrain_height(x, z + e, noise) - terrain_height(x, z - e, noise)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## Bodenhöhe des Terrains an (x,z).
func ground_y(x: float, z: float) -> float:
	return terrain_height(x, z, noise) if noise != null else 0.0


## Platziert eines der Modelle eines Deko-Platzes (`BattleTheme.trees` …) auf Terrain-Höhe
## mit zufälliger Drehung; nicht auf dem Weg. Bäume merken sich ihren Fuß (`tree_feet`).
func _scatter(parent: Node3D, slot: Array[String], x: float, z: float, scale: float) -> Node3D:
	# 0.4 m Radius je Einheit der Skalierung hält den Weg frei.
	if slot.is_empty() or (path != null and path.blocks(x, z, 0.4 * scale)):
		return null
	if _keep_out().has_point(Vector2(x, z)):
		return null
	var tall := slot == theme.trees or slot == theme.landmarks
	for spot: Vector3 in clear_spots + sight_spots if tall else clear_spots:
		if Vector2(x - spot.x, z - spot.y).length() < spot.z + 0.4 * scale:
			return null
	var model := slot[_rng.randi() % slot.size()]
	var at := Vector3(x, ground_y(x, z), z)
	var inst := place_model(parent, model.get_file(), at,
			_rng.randf_range(0.0, 360.0), Vector3.ONE * scale, model.get_base_dir())
	Wind.sway(inst, model, theme.wind)
	_fire_lights -= Fire.kindle(inst, _fire_lights)
	if slot == theme.trees:
		tree_feet.append(at)
		if AmbientParticles.LEAF_TREES.has(model.get_file().get_basename()):
			leaf_crowns.append(AmbientParticles.crown_of(inst))
		elif AmbientParticles.BLOSSOM_TREES.has(model.get_file().get_basename()):
			blossom_crowns.append(AmbientParticles.crown_of(inst))
	return inst


const GRASS_SCALE_FIRST_PERSON := 0.4

## Zufällige Streudeko vor der Festung. Welche Modelle, sagt das Thema; wo und wie groß (m),
## steht hier.
func _decorate() -> void:
	var d := Node3D.new()
	d.name = "Decor"
	_decor = d
	_root.add_child(d)

	var z_back := SPAWN_Z - 2.0    # bis knapp hinter den Spawn
	# Bis kurz vor die Festung; ihre Ecktürme ragen mit ihrer Größe weiter vor.
	var z_front := GOAL_Z - 3.0 * FORTRESS_GROW

	for i in _rng.randi_range(8, 14):
		var sx := (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(9.5, 12.5)
		_scatter(d, theme.trees, sx, _rng.randf_range(z_back, z_front), _rng.randf_range(0.85, 1.2))

	for i in _rng.randi_range(5, 10):
		_scatter(d, theme.rocks, _rng.randf_range(-10.0, 10.0), _rng.randf_range(z_back, z_front), _rng.randf_range(1.6, 2.6))

	# Grasbüschel, für die Draufsicht bemessen; die Ich-Sicht macht sie kleiner (_scale_grass).
	for i in _rng.randi_range(22, 34):
		var tuft := _scatter(d, theme.grass, _rng.randf_range(-11.0, 11.0), _rng.randf_range(z_back, z_front + 0.5), _rng.randf_range(1.2, 2.0))
		if tuft != null:
			grass.append(tuft)

	for i in _rng.randi_range(3, 6):
		var bx := (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(8.5, 10.5)
		_scatter(d, theme.props, bx, _rng.randf_range(SPAWN_Z + 4.0, GOAL_Z - 3.0), 1.0)

	for i in _rng.randi_range(1, 2):
		var lx := (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(10.0, 12.5)
		_scatter(d, theme.landmarks, lx, _rng.randf_range(z_back, z_front), _rng.randf_range(0.8, 1.0))

	for side: float in [-1.0, 1.0]:
		var px := side * _rng.randf_range(9.5, 11.5)
		var pz := _rng.randf_range(SPAWN_Z + 1.0, SPAWN_Z + 5.0)
		var gy := ground_y(px, pz)
		place_model(d, "pillar.gltf", Vector3(px, gy, pz), 0.0, Vector3.ONE)
		place_model(d, "torch_lit.gltf", Vector3(px, gy + 4.0, pz), 0.0, Vector3.ONE)

	_decorate_outskirts(d)
	GroundCover.grow(d, theme, cover_site(), GraphicsQuality.cover(), _rng)


## Wo der Bewuchs wächst: der sichtbare Boden ohne Weg und ohne die Burg hinter der Mauer.
func cover_site() -> GroundCover.Site:
	var site := GroundCover.Site.new()
	site.area = visible_ground_area(_camera)
	site.on_screen = func(x: float, z: float) -> bool: return tile_on_screen(_camera, x, z)
	site.height = ground_y
	site.t_at = func(x: float, z: float) -> float: return BattleTheme.ground_t(noise, x, z)
	site.path = path
	site.keep_out = _keep_out()
	site.trees = tree_feet
	return site


## Burg und Hof hinter der Mauer, samt Versatz der Festung.
func _keep_out() -> Rect2:
	return Rect2(-FIELD_HALF_X, GOAL_Z - 0.5, 2.0 * FIELD_HALF_X + fortress_shift,
			FIELD_Z_FRONT - GOAL_Z + 0.5)


## Das Innenfeld ohne Streudeko: Bahn plus Festung im Vollausbau (m).
const FORTRESS_GROW := FortressModel.SCALE / FortressModel.LAYOUT_SCALE
const FIELD_HALF_X := 11.0 * FORTRESS_GROW
const FIELD_Z_BACK := SPAWN_Z - 3.0
const FIELD_Z_FRONT := GOAL_Z + 11.0 * FORTRESS_GROW
## Zugabe in Bildeinheiten um den Bildstreifen des Innenfelds, für die Breite der Modelle.
const FIELD_CLEARANCE := 4.0


## Radius eines Hains im Umland (m).
const GROVE_RADIUS := 5.0


## Das Umland bis zum Bildrand, ohne Gras (ein Büschel wäre dort ein Knoten für ein Pixel).
func _decorate_outskirts(d: Node3D) -> void:
	var area := visible_ground_area(_camera)
	var field := _field_span()
	for i in _rng.randi_range(10, 15):
		var centre := _outskirts_point(area, field)
		if centre == Vector2.INF:
			continue
		for k in _rng.randi_range(3, 6):
			var p := centre + Vector2.from_angle(_rng.randf_range(0.0, TAU)) * _rng.randf_range(0.0, GROVE_RADIUS)
			if not _blocks_field(p.x, p.y, field) and tile_on_screen(_camera, p.x, p.y):
				_scatter(d, theme.trees, p.x, p.y, _rng.randf_range(0.8, 1.4))
	for i in _rng.randi_range(12, 20):
		var p := _outskirts_point(area, field)
		if p != Vector2.INF:
			_scatter(d, theme.trees, p.x, p.y, _rng.randf_range(0.8, 1.4))
	for i in _rng.randi_range(18, 30):
		var p := _outskirts_point(area, field)
		if p != Vector2.INF:
			_scatter(d, theme.rocks, p.x, p.y, _rng.randf_range(1.8, 3.2))
	for i in _rng.randi_range(3, 6):
		var p := _outskirts_point(area, field)
		if p != Vector2.INF:
			_scatter(d, theme.landmarks, p.x, p.y, _rng.randf_range(0.8, 1.2))


## Zufälliger Punkt im Umland (Verwerfungsverfahren, 16 Versuche), oder Vector2.INF.
func _outskirts_point(area: Rect2, field: Dictionary) -> Vector2:
	for attempt in 16:
		var x := _rng.randf_range(area.position.x, area.end.x)
		var z := _rng.randf_range(area.position.y, area.end.y)
		if _blocks_field(x, z, field) or not tile_on_screen(_camera, x, z):
			continue
		return Vector2(x, z)
	return Vector2.INF


## Bildstreifen (`u_min`/`u_max`) und kleinste Tiefe (`depth`) des Innenfelds.
func _field_span() -> Dictionary:
	var u_min := INF
	var u_max := -INF
	var depth := INF
	for x: float in [-FIELD_HALF_X, FIELD_HALF_X]:
		for z: float in [FIELD_Z_BACK, FIELD_Z_FRONT]:
			u_min = minf(u_min, _screen_u(x, z))
			u_max = maxf(u_max, _screen_u(x, z))
			depth = minf(depth, _view_depth(x, z))
	return {"u_min": u_min, "u_max": u_max, "depth": depth}


## Waagerechte Bildkoordinate eines Bodenpunkts; `basis.x` liegt waagerecht.
func _screen_u(x: float, z: float) -> float:
	return (Vector3(x, 0.0, z) - _camera.global_position).dot(_camera.global_transform.basis.x)


## Abstand eines Bodenpunkts längs der Blickrichtung. Kleiner heißt näher an der Kamera.
func _view_depth(x: float, z: float) -> float:
	return (Vector3(x, 0.0, z) - _camera.global_position).dot(-_camera.global_transform.basis.z)


## Würde etwas bei (x,z) das Innenfeld verstellen? Auf ihm oder im Bild davor.
func _blocks_field(x: float, z: float, field: Dictionary) -> bool:
	if absf(x) <= FIELD_HALF_X and z >= FIELD_Z_BACK and z <= FIELD_Z_FRONT:
		return true
	var u := _screen_u(x, z)
	if u < field["u_min"] - FIELD_CLEARANCE or u > field["u_max"] + FIELD_CLEARANCE:
		return false
	return _view_depth(x, z) < field["depth"] + FIELD_CLEARANCE


static func place_model(parent: Node3D, filename: String, pos: Vector3, yaw_deg: float, scale := Vector3.ONE, subdir := "props") -> Node3D:
	var path := "res://assets/models/%s/%s" % [subdir, filename]
	if not ResourceLoader.exists(path):
		return null
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees.y = yaw_deg
	inst.scale = scale
	parent.add_child(inst)
	return inst


## Abstand der Iso-Kamera vom Drehpunkt (m). Ändert das Bild nicht (orthografisch), muss
## aber groß genug sein, dass kein Hügel vor die Nahebene ragt (`tests/battle_ground_test.gd`).
const CAMERA_DISTANCE := 64.0
## Neigung und Drehung des Kampfblicks (Grad).
const VIEW_PITCH := -30.0
const VIEW_YAW := 45.0
## Anfang der Kamerafahrt (`flight_view`): Neigung, zusätzliche Drehung (Grad), Bildmitte auf
## der Bahn (z, m) und Bildgröße als Anteil des Kampfblicks.
const FLIGHT_PITCH := -55.0
const FLIGHT_YAW := 40.0
const FLIGHT_FROM_Z := SPAWN_Z + 4.0
const FLIGHT_SIZE := 0.4
## Anflug aus der Nähe (`approach`): Anteil der Zeit für den Flug auf die Festung zu; der Rest
## dreht zum Feld.
const APPROACH_SHARE := 0.55
## Tiefe der Schattenkarte ab Kamera (m), zugleich `far`. Muss hinter den Boden reichen
## (etwa 110 m); größer heißt weichere Schatten.
const SHADOW_DISTANCE := 400.0


## Orthografische Iso-Kamera und Sonne; statisch, damit ein Test dieselbe Kamera aufbaut.
## Kameragröße (m) für den weitesten Blick beim Zoom zwischen Karte und Kampf: so groß wird
## die Landschaft gebaut.
static func widest_size(size: float) -> float:
	return size / SceneZoom.FROM


## Kamerafahrt beim Kampfstart (WaveForm.zoom): `t` von 0 bis 1 nach der Zeit, bei 1 genau
## der Kampfblick aus `setup_view` mit der Bildgröße `view_size`. Sie beginnt nah und steil über
## dem Spawn, gedreht, und gleitet die Bahn entlang zur Festung. Das Bild bleibt nie größer
## als der Kampfblick: weiter reicht das Gelände nicht (`widest_size`).
static func flight_view(pivot: Node3D, camera: Camera3D, view_size: float, t: float) -> void:
	var s := smoothstep(0.0, 1.0, t)
	pivot.rotation_degrees = Vector3(lerpf(FLIGHT_PITCH, VIEW_PITCH, s),
			lerpf(VIEW_YAW + FLIGHT_YAW, VIEW_YAW, s), 0.0)
	pivot.position = Vector3(0.0, 0.0, lerpf(FLIGHT_FROM_Z, VIEW_CENTER_Z, s))
	camera.size = view_size * lerpf(FLIGHT_SIZE, 1.0, s)


## Anflug in der Ich-Sicht und im Wehrgang, `t` von 0 bis 1 nach der Zeit: von `from` mit Blick
## auf `focus` (die Festung) bis `turn_at` davor, dann dreht der Blick um und sinkt nach `home`
## mit Neigung `pitch` und Gierwinkel `yaw` (rad). Alles in den Koordinaten der Kamera-Eltern;
## bei 1 genau `home`.
static func approach(t: float, from: Vector3, turn_at: Vector3, focus: Vector3,
		home: Vector3, pitch: float, yaw: float) -> Transform3D:
	var look: Vector2
	var at: Vector3
	if t < APPROACH_SHARE:
		at = from.lerp(turn_at, smoothstep(0.0, 1.0, t / APPROACH_SHARE))
		look = look_towards(focus - at)
	else:
		var s := smoothstep(APPROACH_SHARE, 1.0, t)
		at = turn_at.lerp(home, s)
		var start := look_towards(focus - turn_at)
		look = Vector2(lerpf(start.x, pitch, s),
				start.y + wrapf(yaw - start.y, -PI, PI) * s)
	return Transform3D(Basis.from_euler(Vector3(look.x, look.y, 0.0)), at)


## Neigung (x) und Gierwinkel (y) in rad für den Blick entlang `dir`.
static func look_towards(dir: Vector3) -> Vector2:
	return Vector2(atan2(dir.y, Vector2(dir.x, dir.z).length()), atan2(-dir.x, -dir.z))


static func setup_view(pivot: Node3D, camera: Camera3D, sun: DirectionalLight3D) -> void:
	pivot.rotation_degrees = Vector3(VIEW_PITCH, VIEW_YAW, 0.0)
	# Auf die Bahn zentriert; die Festung steht am Rand.
	pivot.position = Vector3(0.0, 0.0, VIEW_CENTER_Z)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 34.0
	camera.position = Vector3(0.0, 0.0, CAMERA_DISTANCE)
	# Mittags, hinter der Kamera; danach stellt sie SunCycle.
	sun.rotation_degrees = Vector3(-SunCycle.HIGH, pivot.rotation_degrees.y, 0.0)
	# Eine Schattenkarte statt PSSM: die Staffelung liefert mit dieser Orthogonal-Kamera gar
	# keinen Schatten.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = SHADOW_DISTANCE
	# Die Karte spannt sich über die ganze Tiefe bis `far`; beim Standard (4000 m) ist sie
	# zu grob für Schatten.
	camera.far = SHADOW_DISTANCE
	# Klein, weil der Boden keinen Schatten wirft (dress_ground).
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 1.0
