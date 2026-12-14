class_name RampartStage
extends Node3D
## Die Bühne des Wehrgangs (scenes/battle/rampart_stage.tscn, ADR 0035): Blick von der
## Festung der Stufe (FortressModel) über das Gelände der Unit (BattleTheme) auf Skelette mit
## Armbrust. Sie spielt nur vor und weiß nichts von Begriffen und Antworten; der Wehrgang sagt
## ihr, was geschieht.

## Die Plätze der Monster (x, z) in m, in zwei Reihen auf Lücke: vorn 0, 2, 4, hinten 1, 3.
const SLOTS: Array[Vector2] = [Vector2(-9.0, -16.0), Vector2(-6.5, -24.0), Vector2(0.0, -16.0),
		Vector2(6.5, -24.0), Vector2(9.0, -16.0)]
## Monster, die im Wehrgang stehen (Ids aus data/monsters).
const MONSTER_IDS := ["monster.skeleton_minion", "monster.skeleton_rogue",
		"monster.skeleton_warrior"]
const MODEL_DIR := "res://assets/models/"
## Mauerfront der Festung (z, m).
const FORT_FRONT_Z := 0.0
## Standpunkt je Stufe in Mauersegmenten (2 · FortressModel.SCALE): Verschiebung der Festung
## in x, Abstand der Standspalte von der Front in z.
const STAND_SHIFT_X := {0: 0.0, 1: 0.0, 2: 1.0, 3: 1.0, 4: 1.0}
const STAND_Z := {0: 0.58, 1: 0.5, 2: 0.08, 3: 0.08, 4: 0.08}
## Augenhöhe über der Standspalte (m) und Blickziel.
const EYE_HEIGHT := 1.6
const LOOK_AT := Vector3(0.0, 0.0, -15.0)
## Halbe Breite der Standspalte (m).
const STAND_RADIUS := 0.6
## Ausdehnung des Geländes (m) und Kantenlänge seiner Kacheln.
const GROUND_HALF := 60.0
const GROUND_STEP := 2.0
## Höhe der Hügel am Rand (m) und ab welchem Abstand von der Mitte sie ansteigen.
const HILL_HEIGHT := 7.0
const HILL_FROM := 18.0
## Frequenz des Geländerauschens (1/m), wie im Wellenkampf.
const NOISE_FREQUENCY := 0.06
## Wie viele Deko-Modelle des Themas gestreut werden. Das Feld vor der Mauer bis hinter die
## hintere Reihe bleibt frei (halbe Breite und hinterer Rand in m), sonst verdeckt ein Baum
## ein Monster.
const DECOR_COUNT := 40
const FIELD_HALF_X := 13.0
const FIELD_BACK_Z := -29.0
## Nebel von bis (m), in der Hintergrundfarbe des Themas.
const FOG_BEGIN := 30.0
const FOG_END := 70.0
## Himmel oben und am Horizont, und wie viel vom Hintergrund des Themas der Horizont nimmt.
const SKY_TOP := Color(0.36, 0.58, 0.88)
const SKY_HORIZON := Color(0.82, 0.88, 0.94)
const HORIZON_MIX := 0.8
## Radius der Zielmarke (m).
const RING_RADIUS := 0.9
## Höhe über dem Boden, an der die Fragenblase zeigt (m).
const HEAD_HEIGHT := 2.4
## Klickfläche eines Monsters: Breite im Verhältnis zur Höhe auf dem Bildschirm.
const CLICK_ASPECT := 0.6
## Flugzeit der Geschosse (s) und Höhe ihres Bogens (Anteil der Strecke).
const SHOT_TIME := 0.45
const BOLT_TIME := 0.5
const ARC := 0.06
## Spannen vor dem Schuss: Schritte und Abstand (s).
const DRAW_STEPS := 5
const DRAW_STEP_TIME := 0.06
## Wohin ein Bolzen fliegt, von der Kamera aus: knapp unter den Blick.
const BOLT_TARGET := Vector3(0.0, -0.3, -0.6)
## Kamerawackeln beim Einschlag: Stärke (m) und Dauer (s).
const SHAKE := 0.12
const SHAKE_TIME := 0.35

const IDLE := &"general/Idle_A"
const AIM := &"general/Use_Item"
const HIT := &"general/Hit_A"
const DEATH := &"general/Death_A"
const SPAWN := &"general/Spawn_Ground"

## Ein Pfeil oder Bolzen ist eingeschlagen.
signal impact

@onready var _camera: Camera3D = %Camera
@onready var _ground: MeshInstance3D = %Ground
@onready var _fortress: Node3D = %Fortress
@onready var _decor: Node3D = %Decor
@onready var _monsters: Node3D = %Monsters
@onready var _ring: MeshInstance3D = %Ring
var _bow: Bow

var _theme: BattleTheme
var _noise: FastNoiseLite
var _rng := RandomNumberGenerator.new()
## Platz -> { root, anim, model }
var _on_slot: Dictionary = {}
var _camera_home: Vector3
var _shake_left := 0.0


func _ready() -> void:
	_rng.randomize()
	_camera_home = _camera.position
	_ring.visible = false
	_bow = Bow.new()
	_camera.add_child(_bow)


## Stellt das Gelände im Thema auf. Ohne Thema gilt die Vorgabe von BattleTheme.
func setup(theme: BattleTheme) -> void:
	_theme = theme if theme != null else BattleTheme.new()
	var world := $WorldEnvironment as WorldEnvironment
	var sun := $Sun as DirectionalLight3D
	GraphicsQuality.apply_environment(world)
	_theme.apply(world, sun)
	var env := world.environment
	# Die Themen färben den Rand der Draufsicht, nicht einen Himmel: der Horizont nimmt
	# davon nur einen Hauch, damit Gelände und Dunst in der Ferne zusammenpassen.
	var horizon := _theme.background.lerp(SKY_HORIZON, HORIZON_MIX)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = SKY_TOP
	sky_mat.sky_horizon_color = horizon
	sky_mat.ground_horizon_color = horizon
	sky_mat.ground_bottom_color = horizon
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = FOG_BEGIN
	env.fog_depth_end = FOG_END
	env.fog_light_color = horizon
	RenderingServer.global_shader_parameter_set("sun_sin", sin(-sun.rotation.x))
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.frequency = NOISE_FREQUENCY
	_noise = noise
	_ground.mesh = build_ground(noise, _theme)
	var mat := _theme.ground_material() as ShaderMaterial
	if not GraphicsQuality.clouds():
		mat.set_shader_parameter("clouds", 0.0)
	if not GraphicsQuality.patches():
		mat.set_shader_parameter("patch_amount", 0.0)
	_ground.material_override = mat
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scatter_decor(noise)
	raise_fortress(0)


## Baut die Festung der Stufe `tier` (0..4) und stellt die Kamera darauf.
func raise_fortress(tier: int) -> void:
	tier = clampi(tier, 0, FortressTier.MAX_TIER)
	for child in _fortress.get_children():
		_fortress.remove_child(child)
		child.queue_free()
	var seg := 2.0 * FortressModel.SCALE
	_fortress.position = Vector3(float(STAND_SHIFT_X[tier]) * seg, 0.0, 0.0)
	var noise := _noise
	var shift := _fortress.position.x
	FortressModel.build(_fortress, tier, FORT_FRONT_Z,
			func(x: float, z: float) -> float:
				return ground_height(x + shift, z, noise) if noise != null else 0.0,
			FortressModel.SCALE, _theme.fortress_wear if _theme != null else 0.0)
	var stand := Vector3(0.0, 0.0, FORT_FRONT_Z + float(STAND_Z[tier]) * seg)
	stand.y = top_at(_fortress, stand.x, stand.z, STAND_RADIUS)
	_camera.position = stand + Vector3(0.0, EYE_HEIGHT, 0.0)
	_camera.look_at(LOOK_AT)
	_camera_home = _camera.position
	for slot: int in _on_slot:
		_face_camera(_on_slot[slot]["root"], SLOTS[slot])


## Die Oberkante (y, m) aller Meshes unter `root`, die über (x, z) liegen; 0 ohne.
static func top_at(root: Node3D, x: float, z: float, radius: float) -> float:
	var top := 0.0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var box := mi.global_transform * mi.mesh.get_aabb()
		if x + radius < box.position.x or x - radius > box.end.x \
				or z + radius < box.position.z or z - radius > box.end.z:
			continue
		top = maxf(top, box.end.y)
	return top


func _process(delta: float) -> void:
	if _shake_left > 0.0:
		_shake_left = maxf(0.0, _shake_left - delta)
		var k := _shake_left / SHAKE_TIME
		_camera.position = _camera_home + Vector3(_rng.randf_range(-1, 1),
				_rng.randf_range(-1, 1), 0.0) * SHAKE * k
	else:
		_camera.position = _camera_home


## Höhe des Geländes: flach vor der Mauer, zum Rand hin Hügel.
static func ground_height(x: float, z: float, noise: FastNoiseLite) -> float:
	var r := Vector2(x, z * 0.8 + 6.0).length()
	if r <= HILL_FROM:
		return 0.0
	var n := noise.get_noise_2d(x, z) * 0.5 + 0.5
	return smoothstep(HILL_FROM, GROUND_HALF, r) * HILL_HEIGHT * (0.4 + 0.6 * n) * 2.0


static func build_ground(noise: FastNoiseLite, theme: BattleTheme) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := -GROUND_HALF
	while x < GROUND_HALF - 0.001:
		var z := -GROUND_HALF
		while z < GROUND_HALF * 0.5:
			var a := _point(x, z, noise)
			var b := _point(x, z + GROUND_STEP, noise)
			var c := _point(x + GROUND_STEP, z + GROUND_STEP, noise)
			var d := _point(x + GROUND_STEP, z, noise)
			for v: Vector3 in [a, c, b, a, d, c]:
				st.set_color(theme.ground_color(BattleTheme.ground_t(noise, v.x, v.z), v.y))
				st.add_vertex(v)
			z += GROUND_STEP
		x += GROUND_STEP
	st.generate_normals()
	return st.commit()


static func _point(x: float, z: float, noise: FastNoiseLite) -> Vector3:
	return Vector3(x, ground_height(x, z, noise), z)


func _scatter_decor(noise: FastNoiseLite) -> void:
	var models: Array[String] = []
	models.append_array(_theme.trees)
	models.append_array(_theme.rocks)
	models.append_array(_theme.trees)
	if models.is_empty():
		return
	for _i in DECOR_COUNT:
		var x := _rng.randf_range(-GROUND_HALF * 0.7, GROUND_HALF * 0.7)
		var z := _rng.randf_range(-GROUND_HALF * 0.8, -8.0)
		if absf(x) < FIELD_HALF_X and z > FIELD_BACK_Z:
			continue
		var path := MODEL_DIR + models[_rng.randi() % models.size()]
		if not ResourceLoader.exists(path):
			continue
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		inst.position = Vector3(x, ground_height(x, z, noise), z)
		inst.rotation_degrees.y = _rng.randf_range(0.0, 360.0)
		inst.scale = Vector3.ONE * _rng.randf_range(0.9, 1.4)
		_decor.add_child(inst)
		Wind.sway(inst, path, _theme.wind)


## Stellt ein Monster auf den Platz `slot` (0..SLOTS.size()-1), es steigt aus dem Boden.
func spawn(slot: int, monster_id := "") -> void:
	clear(slot)
	if monster_id.is_empty():
		monster_id = MONSTER_IDS[_rng.randi() % MONSTER_IDS.size()]
	var def := ContentRegistry.get_entry("monsters", monster_id)
	var path := str(def.get("model", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var root := Node3D.new()
	var at := SLOTS[slot]
	root.position = Vector3(at.x, 0.0, at.y)
	_monsters.add_child(root)
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * float(def.get("model_scale", 2.4))
	root.add_child(model)
	_face_camera(root, at)
	_arm(model)
	var anim := RigAnimations.attach_player(model, {"general": RigAnimations.general()})
	if anim.has_animation(IDLE):
		anim.get_animation(IDLE).loop_mode = Animation.LOOP_LINEAR
	anim.animation_finished.connect(func(name: StringName) -> void:
		if name in [SPAWN, AIM, HIT] and anim.has_animation(IDLE):
			anim.play(IDLE))
	_play(anim, SPAWN, IDLE)
	_on_slot[slot] = {"root": root, "anim": anim, "model": model}


## Zur Kamera gedreht; das Modell schaut nach +z.
func _face_camera(root: Node3D, at: Vector2) -> void:
	var to_camera := Vector2(_camera_home.x - at.x, _camera_home.z - at.y)
	root.rotation.y = atan2(to_camera.x, to_camera.y)


## Die Armbrust in die rechte Hand (Knochen `handslot.r`).
func _arm(model: Node3D) -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	if skeleton.find_bone("handslot.r") < 0:
		return
	var hold := BoneAttachment3D.new()
	hold.bone_name = "handslot.r"
	skeleton.add_child(hold)
	hold.add_child(Crossbow.build())


func has_monster(slot: int) -> bool:
	return _on_slot.has(slot)


func clear(slot: int) -> void:
	if _on_slot.has(slot):
		(_on_slot[slot]["root"] as Node3D).queue_free()
		_on_slot.erase(slot)


## Die Zielmarke unter dem gewählten Monster; -1 nimmt sie weg.
func select(slot: int) -> void:
	_ring.visible = _on_slot.has(slot)
	if _ring.visible:
		var at := SLOTS[slot]
		_ring.position = Vector3(at.x, 0.05, at.y)


## Bildschirmpunkt über dem Kopf des Monsters; INF, wenn hinter der Kamera.
func head_point(slot: int) -> Vector2:
	return _screen(SLOTS[slot], HEAD_HEIGHT)


## Das Monster unter `point` (Bildschirm), das vorderste bei Überdeckung; -1 für keins.
func slot_at(point: Vector2) -> int:
	var best := -1
	var best_height := 0.0
	for slot: int in _on_slot:
		var feet := _screen(SLOTS[slot], 0.0)
		var head := _screen(SLOTS[slot], HEAD_HEIGHT)
		if feet == Vector2.INF or head == Vector2.INF:
			continue
		var height := feet.y - head.y
		var box := Rect2(feet.x - height * CLICK_ASPECT * 0.5, head.y, height * CLICK_ASPECT, height)
		if box.has_point(point) and height > best_height:
			best = slot
			best_height = height
	return best


func _screen(at: Vector2, height: float) -> Vector2:
	var world := Vector3(at.x, height, at.y)
	if _camera.is_position_behind(world):
		return Vector2.INF
	return _camera.unproject_position(world)


## Der Spieler trifft: Bogen heben, spannen, Pfeil ab, das Monster fällt.
func shoot(slot: int) -> void:
	if not _on_slot.has(slot):
		return
	var at := SLOTS[slot]
	var target := Vector3(at.x, 1.6, at.y)
	_bow.set_raised(true)
	for _i in DRAW_STEPS:
		await get_tree().create_timer(DRAW_STEP_TIME).timeout
		_bow.pull()
	_bow.swing_to(target)
	await get_tree().create_timer(Bow.SWING_TIME).timeout
	if not is_inside_tree():
		return
	var from := _bow.release().origin
	_bow.set_raised(false)
	await _fly(from, target, SHOT_TIME, true)
	impact.emit()
	var entry: Dictionary = _on_slot.get(slot, {})
	if entry.is_empty():
		return
	_on_slot.erase(slot)
	var anim: AnimationPlayer = entry["anim"]
	_play(anim, DEATH, &"")
	var root: Node3D = entry["root"]
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(root, "position:y", -2.5, 0.8).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)


## Das Monster zielt und schießt einen Bolzen auf die Zinne.
func fire_back(slot: int) -> void:
	if not _on_slot.has(slot):
		return
	var entry: Dictionary = _on_slot[slot]
	_play(entry["anim"], AIM, IDLE)
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree():
		return
	var at := SLOTS[slot]
	await _fly(Vector3(at.x, 1.8, at.y + 0.5), _camera_home + _camera.basis * BOLT_TARGET,
			BOLT_TIME, false)
	_shake_left = SHAKE_TIME
	impact.emit()


func _fly(from: Vector3, to: Vector3, time: float, trail: bool) -> void:
	var arrow := Arrow.new()
	arrow.trail = trail
	add_child(arrow)
	arrow.global_position = from
	await arrow.fly(to, from.distance_to(to) * ARC, time)
	arrow.queue_free()


func _play(anim: AnimationPlayer, name: StringName, fallback: StringName) -> void:
	if anim.has_animation(name):
		anim.play(name)
	elif fallback != &"" and anim.has_animation(fallback):
		anim.play(fallback)


## Alles einmal zeigen, solange der Schleier zu ist (FxWarmup): Monster, Pfeil, Ring.
func warm_up() -> void:
	_ring.visible = true
	var arrow := Arrow.new()
	arrow.trail = true
	add_child(arrow)
	arrow.position = _camera_home + Vector3(0.0, -0.5, -4.0)
	await get_tree().process_frame
	await get_tree().process_frame
	arrow.queue_free()
	_ring.visible = false
