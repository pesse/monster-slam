extends Node
## Baut die Kulisse einer Cutscene aus einem BattleTheme: Himmel, Licht, Boden, Festung,
## Bäume und Gras. Den Ablauf (scenes/cutscenes/plan.tscn) fasst sie nicht an.
##
##     tools/godot.sh res://scenes/dev/cutscene_set_forge.tscn -- spring_grove [meadow …]
##
##     … -- --gorge autumn_forest   mit Schlucht quer durchs Bild, für bridge.tscn; schreibt
##                                  scenes/cutscenes/gorge_<Thema>.tscn und …_ground.res
##
## Schreibt sets/<Thema>.tscn und sets/<Thema>_ground.res und ersetzt dabei Handarbeit an
## genau diesen Kulissen. Fester Samen: ein neuer Lauf stellt alles an dieselben Plätze.

const OUT := "res://scenes/cutscenes/sets"
const SKY_SOURCE := "res://scenes/ui/menu_backdrop.tscn"
const CASTLE := "hexagon/building_castle_blue.gltf"
const CASTLE_SPOT := Vector2(15.5, -31.0)
const TERRAIN_SEED := 4711
const SCATTER_SEED := 7
const TREE_TRIES := 46
const GRASS_TRIES := 170
const GROVE_TRIES := 64
const GORGE_OUT := "res://scenes/cutscenes"
## Halbe Breite der Schlucht (m), ein Vielfaches des Bodenrasters. Sie verläuft längs z.
const GORGE_HALF := 4.5
const WATER_Y := -4.8
## Unterkanten der Felsbänder in den Wänden (m).
const LEDGES: Array[float] = [0.0, -1.1, -2.4, -3.8, -5.6]
const GORGE_FROM := -44.0
const GORGE_TO := 22.0
## So weit (m, z) reicht das Wasser, bis an den Horizont.
const WATER_FROM := -240.0

var _top: Node3D
var _noise: FastNoiseLite
var _gorge := false


func _ready() -> void:
	var names := OS.get_cmdline_user_args()
	_gorge = names.has("--gorge")
	names = Array(names).filter(func(arg: String) -> bool: return not arg.begins_with("--"))
	if names.is_empty():
		push_error("Kein Thema genannt, z. B. -- spring_grove")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for theme_name in names:
		if ResourceLoader.exists("res://assets/battle_themes/%s.tres" % theme_name):
			_build(theme_name)
		else:
			push_error("Kein BattleTheme „%s“" % theme_name)
	get_tree().quit()


func _build(theme_name: String) -> void:
	var theme := BattleTheme.named(theme_name)
	_noise = BattleScenery.terrain_noise(TERRAIN_SEED)
	_top = Node3D.new()
	_top.name = "Kulisse"
	add_child(_top)
	_add_light(theme)
	var target := "%s/gorge_%s" % [GORGE_OUT, theme_name] if _gorge else "%s/%s" % [OUT, theme_name]
	_add_ground(theme, target + "_ground.res")
	if _gorge:
		_add_gorge(theme)
	var castle := _add_model(_top, CASTLE, "Festung", CASTLE_SPOT, -20.0, 6.0)
	castle.position.y -= 0.2
	_scatter(theme)
	var scene := PackedScene.new()
	scene.pack(_top)
	var error := ResourceSaver.save(scene, target + ".tscn")
	print("Kulisse %s: %s" % [theme_name, error_string(error)])
	_top.free()


func _add_light(theme: BattleTheme) -> void:
	var menu := (load(SKY_SOURCE) as PackedScene).instantiate()
	var source := menu.get_node("WorldEnvironment") as WorldEnvironment
	var sky := WorldEnvironment.new()
	sky.environment = source.environment.duplicate(true)
	menu.free()
	(sky.environment.sky.sky_material as ProceduralSkyMaterial).ground_horizon_color = Color(0.62, 0.72, 0.78)
	sky.environment.fog_density = 0.006
	_own(sky, _top, "WorldEnvironment")
	var sun := DirectionalLight3D.new()
	sun.light_color = theme.sun_color
	sun.light_energy = theme.sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.rotation_degrees = Vector3(-42, 35, 0)
	_own(sun, _top, "Sonne")


func _add_ground(theme: BattleTheme, mesh_path: String) -> void:
	# build_terrain deckt das Sichtfeld der Kampfkamera; weiter aufgezogen reicht es bis zum Horizont.
	var pivot := Node3D.new()
	var camera := Camera3D.new()
	var sun := DirectionalLight3D.new()
	pivot.add_child(camera)
	add_child(pivot)
	BattleScenery.setup_view(pivot, camera, sun)
	camera.size = 60.0
	var terrain := BattleScenery.build_terrain(camera, _noise, theme)
	ResourceSaver.save(_without_gorge(terrain) if _gorge else terrain, mesh_path, ResourceSaver.FLAG_COMPRESS)
	sun.free()
	pivot.free()
	var ground := MeshInstance3D.new()
	ground.mesh = ResourceLoader.load(mesh_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	BattleScenery.dress_ground(ground, theme, null, GraphicsQuality.Level.FINE)
	# Als Datei statt der zur Laufzeit erzeugten Fassung, sonst landet das Bild in der Szene.
	(ground.material_override as ShaderMaterial).set_shader_parameter("detail",
			load("res://assets/textures/ground/%s.png" % theme.ground_texture))
	_own(ground, _top, "Boden")


## Der Boden ohne die Dreiecke über der Schlucht.
func _without_gorge(mesh: ArrayMesh) -> ArrayMesh:
	var data := MeshDataTool.new()
	data.create_from_surface(mesh, 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in data.get_face_count():
		var middle := 0.0
		for i in 3:
			middle += data.get_vertex(data.get_face_vertex(face, i)).x / 3.0
		if absf(middle) < GORGE_HALF:
			continue
		for i in 3:
			var at := data.get_face_vertex(face, i)
			st.set_color(data.get_vertex_color(at))
			st.set_normal(data.get_vertex_normal(at))
			st.set_uv(data.get_vertex_uv(at))
			st.add_vertex(data.get_vertex(at))
	return st.commit()


## Felswände, Wasser und Brocken an den Kanten.
func _add_gorge(theme: BattleTheme) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SCATTER_SEED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var before: Array[Vector3] = []
		for z in range(int(GORGE_FROM), int(GORGE_TO) + 1):
			var column: Array[Vector3] = []
			for i in LEDGES.size():
				# Nur nach außen versetzt, damit die abgerissene Brücke frei hängt.
				var x := GORGE_HALF + (rng.randf_range(0.0, 0.7) if i > 0 else 0.0)
				var top := BattleScenery.terrain_height(side * GORGE_HALF, z, _noise)
				var y := lerpf(top, LEDGES[-1], LEDGES[i] / LEDGES[-1])
				column.append(Vector3(side * x, y, z))
			if not before.is_empty():
				for i in LEDGES.size() - 1:
					_add_rock(st, before[i], column[i], before[i + 1], side, rng)
					_add_rock(st, column[i], column[i + 1], before[i + 1], side, rng)
			before = column
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	rock.vertex_color_is_srgb = true
	rock.roughness = 1.0
	st.set_material(rock)
	var walls := MeshInstance3D.new()
	walls.mesh = st.commit()
	_own(walls, _top, "Felswaende")
	var surface := ShaderMaterial.new()
	surface.shader = load("res://assets/shaders/gorge_water.gdshader")
	var waves := NoiseTexture2D.new()
	waves.seamless = true
	waves.generate_mipmaps = true
	waves.noise = FastNoiseLite.new()
	surface.set_shader_parameter("noise", waves)
	var plane := PlaneMesh.new()
	plane.size = Vector2(GORGE_HALF * 2.0 + 2.0, GORGE_TO - WATER_FROM)
	plane.material = surface
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.position = Vector3(0, WATER_Y, (GORGE_TO + WATER_FROM) * 0.5)
	_own(water, _top, "Wasser")
	var rocks := _own(Node3D.new(), _top, "Felsbrocken")
	for i in 34:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := lerpf(-26.0, 9.0, i / 33.0) + rng.randf_range(-0.6, 0.6)
		# Frei bleiben die Brückenköpfe.
		if absf(z) < 2.6:
			continue
		var node := _add_model(rocks, theme.rocks[rng.randi() % theme.rocks.size()], "Brocken%d" % i,
				Vector2(side * (GORGE_HALF + rng.randf_range(0.1, 0.6)), z), rng.randf_range(0, 360),
				rng.randf_range(0.35, 0.8))
		node.position.y -= 0.15


## Ein Dreieck der Wand, Vorderseite zur Schlucht.
func _add_rock(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var points: Array[Vector3] = [a, b, c]
	if normal.x * side > 0.0:
		points = [a, c, b]
		normal = -normal
	var tone := rng.randf_range(0.8, 1.05)
	for point in points:
		st.set_color(Color(0.5 * tone, 0.42 * tone, 0.35 * tone))
		st.set_normal(normal)
		st.add_vertex(point)


func _scatter(theme: BattleTheme) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SCATTER_SEED
	var trees := _own(Node3D.new(), _top, "Baeume")
	for i in TREE_TRIES:
		var spot := _random_spot(rng, 12.0, 38.0)
		if _tree_allowed(spot):
			_add_model(trees, theme.trees[rng.randi() % theme.trees.size()], "Baum%d" % i, spot,
					rng.randf_range(0, 360), rng.randf_range(0.9, 1.5))
	if _gorge:
		_add_grove(theme, trees, rng)
	var grass := _own(Node3D.new(), _top, "Gras")
	for i in GRASS_TRIES:
		var spot := _random_spot(rng, 2.6, 17.0)
		if _grass_allowed(spot):
			_add_model(grass, theme.grass[rng.randi() % theme.grass.size()], "Gras%d" % i, spot,
					rng.randf_range(0, 360), rng.randf_range(0.35, 0.75))


## Dichter Wald längs der Schlucht, vorn niedriger; frei bleiben Brückenköpfe und Festung.
func _add_grove(theme: BattleTheme, trees: Node, rng: RandomNumberGenerator) -> void:
	for i in GROVE_TRIES:
		var side := -1.0 if i % 2 == 0 else 1.0
		var spot := Vector2(side * rng.randf_range(6.2, 21.0), rng.randf_range(-30.0, -4.0))
		var hides_castle := spot.x > 0.0 and absf(spot.x + spot.y * 0.42 - 1.5) < 4.5
		if hides_castle or spot.distance_to(CASTLE_SPOT) < 9.0:
			continue
		_add_model(trees, theme.trees[i / 2 % theme.trees.size()], "Hain%d" % i, spot,
				rng.randf_range(0, 360), rng.randf_range(0.6, 1.0))


func _random_spot(rng: RandomNumberGenerator, near: float, far: float) -> Vector2:
	var angle := rng.randf_range(0, TAU)
	return Vector2(sin(angle), cos(angle)) * rng.randf_range(near, far)


## Frei bleiben der Platz vor den Kameras, der Weg nach links und der Blick auf die Festung.
func _tree_allowed(spot: Vector2) -> bool:
	if _gorge and (absf(spot.x) < GORGE_HALF + 1.6 or (absf(spot.y) < 3.0 and absf(spot.x) < 16.0)):
		return false
	var before_cameras := spot.y > 3.0 and spot.length() < 25.0
	var on_path := spot.x < -4.0 and absf(spot.y - 1.0) < 5.0
	var at_last_camera := spot.distance_to(Vector2(6, 5)) < 6.0
	var hides_castle := spot.distance_to(CASTLE_SPOT * 0.6) < 9.0 or spot.distance_to(CASTLE_SPOT) < 9.0
	return not (before_cameras or on_path or at_last_camera or hides_castle)


## Frei bleibt, wo die Figuren vor der Staffelei stehen.
func _grass_allowed(spot: Vector2) -> bool:
	if _gorge:
		return absf(spot.x) > GORGE_HALF + 0.2 and absf(spot.y) > 0.9
	return not (absf(spot.x) < 3.2 and spot.y > 0.0) and spot.distance_to(Vector2(-9, 1)) >= 2.4


func _add_model(parent: Node, path: String, node_name: String, spot: Vector2, yaw: float, size: float) -> Node3D:
	var scene := load("res://assets/models/" + path) as PackedScene
	var node := scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	node.position = Vector3(spot.x, BattleScenery.terrain_height(spot.x, spot.y, _noise), spot.y)
	node.rotation_degrees.y = yaw
	node.scale = Vector3.ONE * size
	_own(node, parent, node_name)
	return node


func _own(node: Node, parent: Node, node_name: String) -> Node:
	node.name = node_name
	parent.add_child(node)
	node.owner = _top
	return node
