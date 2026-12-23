extends Node
## Baut die Kulisse einer Cutscene aus einem BattleTheme: Himmel, Licht, Boden, Festung,
## Bäume und Gras. Den Ablauf (scenes/dev/cutscenes/plan.tscn) fasst sie nicht an.
##
##     tools/godot.sh res://scenes/dev/cutscene_set_forge.tscn -- spring_grove [meadow …]
##
## Schreibt sets/<Thema>.tscn und sets/<Thema>_ground.res und ersetzt dabei Handarbeit an
## genau diesen Kulissen. Fester Samen: ein neuer Lauf stellt alles an dieselben Plätze.

const OUT := "res://scenes/dev/cutscenes/sets"
const SKY_SOURCE := "res://scenes/ui/menu_backdrop.tscn"
const CASTLE := "hexagon/building_castle_blue.gltf"
const CASTLE_SPOT := Vector2(15.5, -31.0)
const TERRAIN_SEED := 4711
const SCATTER_SEED := 7
const TREE_TRIES := 46
const GRASS_TRIES := 170

var _top: Node3D
var _noise: FastNoiseLite


func _ready() -> void:
	var names := OS.get_cmdline_user_args()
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
	_add_ground(theme, "%s/%s_ground.res" % [OUT, theme_name])
	var castle := _add_model(_top, CASTLE, "Festung", CASTLE_SPOT, -20.0, 6.0)
	castle.position.y -= 0.2
	_scatter(theme)
	var scene := PackedScene.new()
	scene.pack(_top)
	var error := ResourceSaver.save(scene, "%s/%s.tscn" % [OUT, theme_name])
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
	ResourceSaver.save(BattleScenery.build_terrain(camera, _noise, theme), mesh_path, ResourceSaver.FLAG_COMPRESS)
	sun.free()
	pivot.free()
	var ground := MeshInstance3D.new()
	ground.mesh = ResourceLoader.load(mesh_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	BattleScenery.dress_ground(ground, theme, null, GraphicsQuality.Level.FINE)
	# Als Datei statt der zur Laufzeit erzeugten Fassung, sonst landet das Bild in der Szene.
	(ground.material_override as ShaderMaterial).set_shader_parameter("detail",
			load("res://assets/textures/ground/%s.png" % theme.ground_texture))
	_own(ground, _top, "Boden")


func _scatter(theme: BattleTheme) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SCATTER_SEED
	var trees := _own(Node3D.new(), _top, "Baeume")
	for i in TREE_TRIES:
		var spot := _random_spot(rng, 12.0, 38.0)
		if _tree_allowed(spot):
			_add_model(trees, theme.trees[rng.randi() % theme.trees.size()], "Baum%d" % i, spot,
					rng.randf_range(0, 360), rng.randf_range(0.9, 1.5))
	var grass := _own(Node3D.new(), _top, "Gras")
	for i in GRASS_TRIES:
		var spot := _random_spot(rng, 2.6, 17.0)
		if _grass_allowed(spot):
			_add_model(grass, theme.grass[rng.randi() % theme.grass.size()], "Gras%d" % i, spot,
					rng.randf_range(0, 360), rng.randf_range(0.35, 0.75))


func _random_spot(rng: RandomNumberGenerator, near: float, far: float) -> Vector2:
	var angle := rng.randf_range(0, TAU)
	return Vector2(sin(angle), cos(angle)) * rng.randf_range(near, far)


## Frei bleiben der Platz vor den Kameras, der Weg nach links und der Blick auf die Festung.
func _tree_allowed(spot: Vector2) -> bool:
	var before_cameras := spot.y > 3.0 and spot.length() < 25.0
	var on_path := spot.x < -4.0 and absf(spot.y - 1.0) < 5.0
	var at_last_camera := spot.distance_to(Vector2(6, 5)) < 6.0
	var hides_castle := spot.distance_to(CASTLE_SPOT * 0.6) < 9.0 or spot.distance_to(CASTLE_SPOT) < 9.0
	return not (before_cameras or on_path or at_last_camera or hides_castle)


## Frei bleibt, wo die Figuren vor der Staffelei stehen.
func _grass_allowed(spot: Vector2) -> bool:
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
