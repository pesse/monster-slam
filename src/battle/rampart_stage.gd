class_name RampartStage
extends Node3D
## Die Bühne des Wehrgangs (scenes/battle/rampart_stage.tscn, ADR 0035): Blick von der
## Festung der Stufe (FortressModel) über die Landschaft des Kampfs (BattleScenery) auf
## Skelette mit Armbrust. Sie spielt nur vor und weiß nichts von Begriffen und Antworten;
## der Wehrgang sagt ihr, was geschieht.

## Mauerfront der Festung (z, m), wie im Kampf.
const FORT_FRONT_Z := BattleScenery.GOAL_Z
## Die Plätze der Monster (x, z) in m, von links nach rechts in einem Bogen vor der Front.
const SLOTS: Array[Vector2] = [Vector2(-14.5, FORT_FRONT_Z - 12.0),
		Vector2(-11.5, FORT_FRONT_Z - 17.0), Vector2(-7.0, FORT_FRONT_Z - 24.0),
		Vector2(0.0, FORT_FRONT_Z - 16.0), Vector2(7.0, FORT_FRONT_Z - 24.0),
		Vector2(11.5, FORT_FRONT_Z - 17.0), Vector2(14.5, FORT_FRONT_Z - 12.0)]
## In dieser Reihenfolge füllen sich die Plätze: von der Mitte nach außen.
const FILL_ORDER: Array[int] = [3, 2, 4, 1, 5, 0, 6]
## Um jeden Platz steht keine Deko (m).
const SLOT_CLEARANCE := 4.0
## Auf der Sichtlinie zu jedem Platz steht kein Baum: halbe Breite und Schrittweite (m).
const SIGHT_CLEARANCE := 2.5
const SIGHT_STEP := 2.5
## Monster, die im Wehrgang stehen (Ids aus data/monsters).
const MONSTER_IDS := ["monster.skeleton_minion", "monster.skeleton_rogue",
		"monster.skeleton_warrior"]
## Standpunkt je Stufe in Mauersegmenten (2 · FortressModel.SCALE): Verschiebung der Festung
## in x, Abstand der Standspalte von der Front in z.
const STAND_SHIFT_X := {0: 0.0, 1: 0.0, 2: 0.9, 3: 0.9, 4: 0.9}
const STAND_Z := {0: 0.4, 1: 0.4, 2: 0.08, 3: 0.08, 4: 0.08}
## Augenhöhe über der Standspalte (m) und Blickziel.
const EYE_HEIGHT := 1.6
## Dauer der Kamerafahrt beim Kampfstart (s).
const FLIGHT_TIME := 4.0
## Kamerafahrt (`fly`) relativ zum Stand (m): Anfang über dem Feld, Blickziel in der Festung.
const FLIGHT_FROM := Vector3(6.0, 4.0, -26.0)
const FLIGHT_FOCUS := Vector3(0.0, -3.5, 3.0)
const LOOK_AT := Vector3(0.0, 0.0, FORT_FRONT_Z - 15.0)
## Wie weit sich die Kamera vom Blickziel weg schwenken lässt (rad).
const PAN_YAW := deg_to_rad(70.0)
const PAN_PITCH := deg_to_rad(20.0)
## Schwenk auf ein Monster: Dauer (s), Körpermitte (m über dem Boden) und deren Bildhöhe
## (Anteil von oben), zwischen Kopfleiste und Frageblase.
const TURN_TIME := 0.35
const BODY_HEIGHT := 1.8
const BODY_SCREEN_Y := 0.34
## Halbe Breite der Standspalte (m).
const STAND_RADIUS := 0.6
## Radius der Zielmarke (m).
const RING_RADIUS := 0.9
## Zugabe um den Umriss eines Monsters beim Anklicken (m).
const CLICK_PAD := 0.25
## Halbe Schädelbreite, als Anteil der Schädelhöhe über dem höchsten Knochen.
const HEAD_HALF_WIDTH := 0.6
## Flugzeit der Geschosse (s) und Höhe ihres Bogens (Anteil der Strecke).
const SHOT_TIME := 0.45
const BOLT_TIME := 0.5
const ARC := 0.06
## Spannen vor dem Schuss: Schritte und Abstand (s).
const DRAW_STEPS := 5
const DRAW_STEP_TIME := 0.06
## Wohin ein Bolzen fliegt, von der Kamera aus: knapp unter den Blick.
const BOLT_TARGET := Vector3(0.0, -0.3, -0.6)
## Wo das „+N XP“ über dem Boden beginnt und wie weit es steigt (m).
const XP_HEIGHT := 3.0
const XP_RISE := 2.0
## Kamerawackeln beim Einschlag: Stärke (m) und Dauer (s).
const SHAKE := 0.12
const SHAKE_TIME := 0.35
## Explosionspfeil: in diesem Umkreis (m) zucken die Nachbarn. Reicht bis zum nächsten Platz
## auf jeder Seite (SLOTS).
const BLAST_FLINCH_RADIUS := 11.0
## So lange (s) ist die Explosion zu sehen, bevor etwas sie verdecken darf.
const BLAST_SETTLE := 1.2

## Ruhe: die Armbrust vor dem Bauch, Lauf nach vorn.
const IDLE := &"tools/Holding_A"
const AIM := &"ranged/Ranged_1H_Shoot"
## Übergang zwischen zwei Animationen (s).
const BLEND_TIME := 0.2
## Zeiten in AIM (s): der Clip beginnt und endet mit hängendem Arm, gespielt wird nur das
## Stück mit erhobener Armbrust. Ab AIM_FROM ist sie fast oben, AIM_RELEASE ist der Rückstoß,
## ab AIM_UNTIL geht es zurück in IDLE, bevor der Arm sinkt.
const AIM_FROM := 0.2
const AIM_RELEASE := 0.35
const AIM_UNTIL := 0.75
## Vom Beginn des Zielens bis der Bolzen die Armbrust verlässt (s).
const RELEASE_TIME := AIM_RELEASE - AIM_FROM
## Mündung der Armbrust in deren Modell (m, vor der Skalierung des Monsters).
const MUZZLE := Vector3(0.0, 0.05, 1.1)
const HIT := &"general/Hit_A"
const DEATH := &"general/Death_A"
const SPAWN := &"general/Spawn_Ground"

## Der Golem des Lückentexts (ADR 0041, Nachtrag): steigt bei GOLEM_FROM (x, z in m) aus dem
## Boden, läuft mit ClozeBoss.RUN_SPEED bis GOLEM_TO und steht dort über der Tafel.
const GOLEM_FROM := Vector2(0.0, FORT_FRONT_Z - 54.0)
const GOLEM_TO := Vector2(0.0, FORT_FRONT_Z - 46.0)
## Farbe und Größe seiner Explosionen, beim Auftritt und beim Zerplatzen.
const GOLEM_BURST_COLOR := BossAura.GLOW
const GOLEM_BURST_SCALE := 2.6
const GOLEM_IDLE := &"general/Idle_A"
const GOLEM_RUN := &"movement/Running_A"
const CROSSBOW := preload("res://assets/models/monsters/Skeleton_Crossbow.gltf")

## Ein Pfeil oder Bolzen ist eingeschlagen.
signal impact

@onready var _camera: Camera3D = %Camera
@onready var _ground: MeshInstance3D = %Ground
@onready var _fortress: Node3D = %Fortress
@onready var _pivot: Node3D = %CameraPivot
@onready var _iso_camera: Camera3D = %IsoCamera
@onready var _monsters: Node3D = %Monsters
@onready var _ring: MeshInstance3D = %Ring
var _bow: Bow
## Explosionspfeil gelernt (FirstPersonView.explodes_for): der Pfeil glüht, ein Treffer
## platzt als Blast. Vor `warm_up` setzen.
var explosive := false

var _theme: BattleTheme
var _scenery: BattleScenery
var _rng := RandomNumberGenerator.new()
## Platz -> { root, anim, model, skeleton, crown: Schädel über dem höchsten Knochen (m) }
var _on_slot: Dictionary = {}
var _camera_home: Vector3
## Blickrichtung zu LOOK_AT (x Neigung, y Gierwinkel, rad).
var _look_home := Vector2.ZERO
var _turn: Tween
var _shake_left := 0.0
## Läuft die Kamerafahrt (`fly`)? Dann führt sie die Kamera.
var _flying := false
## Der Golem: { root, anim }, leer ohne.
var _golem: Dictionary = {}


func _ready() -> void:
	_rng.randomize()
	_camera_home = _camera.position
	_ring.visible = false
	_bow = Bow.new()
	_camera.add_child(_bow)


## Stellt die Landschaft des Kampfs im Thema auf, so weit wie im Kampf,
## mit dem Nebel der Ich-Sicht. Ohne Thema gilt die Vorgabe von BattleTheme.
func setup(theme: BattleTheme) -> void:
	_theme = theme if theme != null else BattleTheme.new()
	var world := $WorldEnvironment as WorldEnvironment
	var sun := $Sun as DirectionalLight3D
	BattleScenery.setup_view(_pivot, _iso_camera, sun)
	var air_area := BattleScenery.visible_ground_area(_iso_camera)
	_iso_camera.size = BattleScenery.widest_size(_iso_camera.size)
	world.environment = world.environment.duplicate() as Environment
	_theme.apply(world, sun)
	GraphicsQuality.apply_environment(world)
	EventBus.graphics_quality_changed.connect(func() -> void:
			GraphicsQuality.apply_environment($WorldEnvironment as WorldEnvironment))
	var env := world.environment
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = env.background_color
	env.fog_depth_begin = FirstPersonView.FOG_BEGIN
	env.fog_depth_end = FirstPersonView.FOG_END
	_scenery = BattleScenery.new(self, _ground, _iso_camera, _theme, _rng)
	for at in SLOTS:
		_scenery.clear_spots.append(Vector3(at.x, at.y, SLOT_CLEARANCE))
		var stand := Vector2(0.0, FORT_FRONT_Z)
		for i in floori(stand.distance_to(at) / SIGHT_STEP):
			var on_line := stand.move_toward(at, i * SIGHT_STEP)
			_scenery.sight_spots.append(Vector3(on_line.x, on_line.y, SIGHT_CLEARANCE))
	_scenery.fortress_shift = float(STAND_SHIFT_X.values().max()) * 2.0 * FortressModel.SCALE
	_scenery.build()
	_scenery.scale_grass(BattleScenery.GRASS_SCALE_FIRST_PERSON)
	_scenery.add_air(air_area, func() -> bool: return true)
	SunCycle.attach(self, sun, _pivot)
	raise_fortress(0)


## Baut die Festung der Stufe `tier` (0..4) und stellt die Kamera darauf.
func raise_fortress(tier: int) -> void:
	tier = clampi(tier, 0, FortressTier.MAX_TIER)
	for child in _fortress.get_children():
		_fortress.remove_child(child)
		child.queue_free()
	var seg := 2.0 * FortressModel.SCALE
	_fortress.position = Vector3(float(STAND_SHIFT_X[tier]) * seg, 0.0, 0.0)
	var scenery := _scenery
	var shift := _fortress.position.x
	FortressModel.build(_fortress, tier, FORT_FRONT_Z,
			func(x: float, z: float) -> float:
				return scenery.ground_y(x + shift, z) if scenery != null else 0.0,
			FortressModel.SCALE, _theme.fortress_wear if _theme != null else 0.0)
	var stand := Vector3(0.0, 0.0, FORT_FRONT_Z + float(STAND_Z[tier]) * seg)
	stand.y = top_at(_fortress, stand.x, stand.z, STAND_RADIUS)
	_camera.position = stand + Vector3(0.0, EYE_HEIGHT, 0.0)
	_stop_turn()
	_camera.look_at(LOOK_AT)
	_look_home = Vector2(_camera.rotation.x, _camera.rotation.y)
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
	if _flying:
		return
	if _shake_left > 0.0:
		_shake_left = maxf(0.0, _shake_left - delta)
		var k := _shake_left / SHAKE_TIME
		_camera.position = _camera_home + Vector3(_rng.randf_range(-1, 1),
				_rng.randf_range(-1, 1), 0.0) * SHAKE * k
	else:
		_camera.position = _camera_home


## Kamerafahrt beim Kampfstart (RampartForm.zoom): `t` von 0 bis 1 nach der Zeit, vom Feld mit
## Blick auf die Festung, im Flug umgedreht, auf den Wehrgang (BattleScenery.approach); bei 1
## genau der Blick vom Stand.
func fly(t: float) -> void:
	_stop_turn()
	_flying = t < 1.0
	var view := BattleScenery.approach(t, _camera_home + FLIGHT_FROM,
			_camera_home + FLIGHT_FOCUS, _camera_home, _look_home.x, _look_home.y)
	_camera.position = view.origin
	_camera.rotation = view.basis.get_euler()


## Schwenkt die Kamera mit der gezogenen Maus (`by` in Pixeln): das Bild folgt dem Zeiger.
func pan(by: Vector2) -> void:
	_stop_turn()
	var per_pixel := deg_to_rad(_camera.fov) / get_viewport().get_visible_rect().size.y
	_camera.rotation.x = clampf(_camera.rotation.x + by.y * per_pixel,
			_look_home.x - PAN_PITCH, _look_home.x + PAN_PITCH)
	_camera.rotation.y = clampf(_camera.rotation.y + by.x * per_pixel,
			_look_home.y - PAN_YAW, _look_home.y + PAN_YAW)


## Schwenkt auf den Platz `slot`: waagerecht in die Bildmitte, in der Höhe auf BODY_SCREEN_Y.
func center_on(slot: int) -> void:
	var to := _ground_at(SLOTS[slot]) + Vector3(0.0, BODY_HEIGHT, 0.0) - _camera_home
	var above_middle := atan((1.0 - 2.0 * BODY_SCREEN_Y) * tan(deg_to_rad(_camera.fov) * 0.5))
	_turn_to(Vector2(atan2(to.y, Vector2(to.x, to.z).length()) - above_middle,
			atan2(-to.x, -to.z)))


## Schwenkt zurück auf LOOK_AT.
func look_home() -> void:
	_turn_to(_look_home)


func _turn_to(look: Vector2) -> void:
	_stop_turn()
	_turn = create_tween()
	_turn.tween_property(_camera, "rotation", Vector3(look.x, look.y, 0.0), TURN_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_turn() -> void:
	if _turn != null:
		_turn.kill()


## Die Plätze für `count` Monster, aufsteigend.
static func slots_for(count: int) -> Array[int]:
	var out: Array[int] = FILL_ORDER.slice(0, count)
	out.sort()
	return out


## Zeigt oder verbirgt alle Monster auf dem Feld; sie bleiben, wo sie stehen.
func show_monsters(on: bool) -> void:
	_monsters.visible = on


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
	root.position = _ground_at(SLOTS[slot])
	_monsters.add_child(root)
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * float(def.get("model_scale", 2.4))
	root.add_child(model)
	var skeleton := _skeleton(model)
	_face_camera(root, SLOTS[slot])
	var crossbow := _arm(model)
	var anim := RigAnimations.attach_player(model, {"general": RigAnimations.general(),
			"ranged": RigAnimations.ranged(), "tools": RigAnimations.tools()})
	anim.playback_default_blend_time = BLEND_TIME
	if anim.has_animation(IDLE):
		anim.get_animation(IDLE).loop_mode = Animation.LOOP_LINEAR
	anim.animation_finished.connect(func(name: StringName) -> void:
		if name in [SPAWN, AIM, HIT] and anim.has_animation(IDLE):
			anim.play(IDLE))
	var crown := 0.0
	if skeleton != null:
		crown = _mesh_top(model) - _bone_top(skeleton)
	_play(anim, SPAWN, IDLE)
	root.visible = false
	anim.mixer_applied.connect(func() -> void: root.visible = true, CONNECT_ONE_SHOT)
	_on_slot[slot] = {"root": root, "anim": anim, "model": model, "skeleton": skeleton,
			"crown": crown, "crossbow": crossbow}


func _ground_at(at: Vector2) -> Vector3:
	return Vector3(at.x, _scenery.ground_y(at.x, at.y) if _scenery != null else 0.0, at.y)


static func _skeleton(model: Node3D) -> Skeleton3D:
	var found := model.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


## Höchster Punkt aller Meshes in Ruhehaltung (y, m).
static func _mesh_top(model: Node3D) -> float:
	var top := -INF
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null:
			top = maxf(top, (mi.global_transform * mi.mesh.get_aabb()).end.y)
	return top


## Höchster Knochen (y, m).
static func _bone_top(skeleton: Skeleton3D) -> float:
	var top := -INF
	for p in _bone_points(skeleton):
		top = maxf(top, p.y)
	return top


static func _bone_points(skeleton: Skeleton3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in skeleton.get_bone_count():
		points.append(skeleton.global_transform * skeleton.get_bone_global_pose(i).origin)
	return points


## Zur Kamera gedreht; das Modell schaut nach +z.
func _face_camera(root: Node3D, at: Vector2) -> void:
	var to_camera := Vector2(_camera_home.x - at.x, _camera_home.z - at.y)
	root.rotation.y = atan2(to_camera.x, to_camera.y)


## Die Armbrust des Skeletons-Packs in die rechte Hand (Knochen `handslot.r`); null ohne
## diesen Knochen.
func _arm(model: Node3D) -> Node3D:
	var skeleton := _skeleton(model)
	if skeleton == null or skeleton.find_bone("handslot.r") < 0:
		return null
	var hold := BoneAttachment3D.new()
	hold.bone_name = "handslot.r"
	skeleton.add_child(hold)
	var crossbow := CROSSBOW.instantiate() as Node3D
	# Der Lauf liegt im Modell auf +z, in den Ranged-Posen zeigt +x des Knochens zum Ziel.
	crossbow.rotation.y = PI / 2.0
	hold.add_child(crossbow)
	return crossbow


func has_monster(slot: int) -> bool:
	return _on_slot.has(slot)


func clear(slot: int) -> void:
	if _on_slot.has(slot):
		var root := _on_slot[slot]["root"] as Node3D
		_monsters.remove_child(root)
		root.queue_free()
		_on_slot.erase(slot)


## Die Zielmarke unter dem gewählten Monster; -1 nimmt sie weg.
func select(slot: int) -> void:
	_ring.visible = _on_slot.has(slot)
	if _ring.visible:
		_ring.position = _ground_at(SLOTS[slot]) + Vector3(0.0, 0.05, 0.0)


## Bildschirmpunkt über dem Kopf des Monsters; INF ohne Monster oder hinter der Kamera.
func head_point(slot: int) -> Vector2:
	var shape := outline(slot)
	if shape.is_empty():
		return Vector2.INF
	var top := shape[0]
	for p in shape:
		if p.y < top.y:
			top = p
	var feet := _camera.unproject_position(_ground_at(SLOTS[slot]))
	return Vector2(feet.x, top.y)


## Auf welcher Seite der Blickrichtung der Platz liegt: -1 links, 1 rechts.
func side_of(slot: int) -> float:
	return -1.0 if _camera.to_local(_ground_at(SLOTS[slot])).x < 0.0 else 1.0


## Das Monster unter `point` (Bildschirm), das vorderste bei Überdeckung; -1 für keins.
func slot_at(point: Vector2) -> int:
	var best := -1
	var best_depth := INF
	for slot: int in _on_slot:
		var shape := outline(slot)
		if shape.is_empty() or not Geometry2D.is_point_in_polygon(point, shape):
			continue
		var depth := _camera.global_position.distance_to(_ground_at(SLOTS[slot]))
		if depth < best_depth:
			best = slot
			best_depth = depth
	return best


## Umriss des Monsters im Bild: Hülle seiner Knochen in der aktuellen Haltung und des
## Schädels darüber, und um CLICK_PAD erweitert; leer ohne Monster oder hinter der Kamera.
func outline(slot: int) -> PackedVector2Array:
	var entry: Dictionary = _on_slot.get(slot, {})
	var skeleton: Skeleton3D = entry.get("skeleton")
	if skeleton == null or not is_instance_valid(skeleton):
		return PackedVector2Array()
	var points := _bone_points(skeleton)
	var top := points[0]
	for p in points:
		if p.y > top.y:
			top = p
	var crown := float(entry["crown"])
	var centre := top + Vector3(0.0, crown * 0.5, 0.0)
	var side := _camera.global_basis.x * crown * HEAD_HALF_WIDTH
	for up: float in [-0.5, 0.5]:
		points.append(centre + side + Vector3(0.0, crown * up, 0.0))
		points.append(centre - side + Vector3(0.0, crown * up, 0.0))
	var screen := PackedVector2Array()
	for p in points:
		if _camera.is_position_behind(p):
			return PackedVector2Array()
		screen.append(_camera.unproject_position(p))
	var base := _ground_at(SLOTS[slot])
	var pad := CLICK_PAD * _camera.unproject_position(base).distance_to(
			_camera.unproject_position(base + Vector3.UP))
	var grown := Geometry2D.offset_polygon(Geometry2D.convex_hull(screen), pad)
	return grown[0] if not grown.is_empty() else PackedVector2Array()


## Der Spieler trifft: Bogen heben, spannen, Pfeil ab, das Monster fällt.
func shoot(slot: int) -> void:
	if not _on_slot.has(slot):
		return
	var target := _ground_at(SLOTS[slot]) + Vector3(0.0, 1.6, 0.0)
	_bow.set_raised(true)
	for _i in DRAW_STEPS:
		await get_tree().create_timer(DRAW_STEP_TIME, false).timeout
		_bow.pull()
	_bow.swing_to(target)
	await get_tree().create_timer(Bow.SWING_TIME, false).timeout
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
	var root: Node3D = entry["root"]
	Sfx.play(&"skeleton_fall")
	if explosive:
		_blast(slot)
		root.queue_free()
		return
	_play(anim, DEATH, &"")
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(root, "position:y", -2.5, 0.8).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)


## Die Explosion auf dem Platz `slot`. Die Nachbarn zucken nur.
func _blast(slot: int) -> void:
	var fx := Blast.new()
	fx.position = _ground_at(SLOTS[slot])
	add_child(fx)
	_shake_left = SHAKE_TIME
	for other: int in _on_slot:
		var anim: AnimationPlayer = _on_slot[other]["anim"]
		# Wer noch aus dem Boden steigt, spielt das zu Ende.
		if SLOTS[other].distance_to(SLOTS[slot]) <= BLAST_FLINCH_RADIUS \
				and anim.current_animation != SPAWN:
			_play(anim, HIT, &"")


## „+N XP“ über dem Platz `slot`, auch wenn das Monster schon fällt.
func show_xp(slot: int, amount: int) -> void:
	var popup := XpPopup.of(amount)
	popup.fix_on_screen()
	popup.position = _ground_at(SLOTS[slot]) + Vector3(0.0, XP_HEIGHT, 0.0)
	add_child(popup)
	popup.rise(XP_RISE)


## Wo der Bolzen des Monsters startet: die Mündung seiner Armbrust in der jetzigen Pose,
## ohne Armbrust über seinem Platz.
func muzzle(slot: int) -> Vector3:
	var crossbow: Node3D = _on_slot[slot]["crossbow"] if _on_slot.has(slot) else null
	if is_instance_valid(crossbow):
		return crossbow.global_transform * MUZZLE
	return _ground_at(SLOTS[slot]) + Vector3(0.0, 1.8, 0.5)


## Das Monster zielt und schießt einen Bolzen auf die Zinne.
func fire_back(slot: int) -> void:
	if not _on_slot.has(slot):
		return
	var entry: Dictionary = _on_slot[slot]
	var anim: AnimationPlayer = entry["anim"]
	_play(anim, AIM, IDLE)
	if anim.current_animation == AIM:
		anim.seek(AIM_FROM)
		get_tree().create_timer(AIM_UNTIL - AIM_FROM, false).timeout.connect(func() -> void:
			if is_instance_valid(anim) and anim.current_animation == AIM:
				anim.play(IDLE))
	await get_tree().create_timer(RELEASE_TIME, false).timeout
	if not is_inside_tree():
		return
	Sfx.play(&"crossbow_shot")
	await _fly(muzzle(slot), _camera_home + _camera.basis * BOLT_TARGET, BOLT_TIME, false)
	_shake_left = SHAKE_TIME
	impact.emit()


func _fly(from: Vector3, to: Vector3, time: float, trail: bool) -> void:
	var arrow := Arrow.new()
	arrow.trail = trail
	arrow.glowing = trail and explosive
	add_child(arrow)
	arrow.global_position = from
	await arrow.fly(to, from.distance_to(to) * ARC, time)
	arrow.queue_free()


func _play(anim: AnimationPlayer, name: StringName, fallback: StringName) -> void:
	if anim.has_animation(name):
		anim.play(name)
	elif fallback != &"" and anim.has_animation(fallback):
		anim.play(fallback)


## Baut den Golem aus dem Monster-Eintrag `def` schon versteckt auf, damit sein Auftritt
## (`raise_golem`) nicht stockt.
func prepare_golem(def: Dictionary) -> void:
	clear_golem()
	var path := str(def.get("model", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var root := Node3D.new()
	root.position = _ground_at(GOLEM_FROM)
	root.visible = false
	_monsters.add_child(root)
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * float(def.get("model_scale", 2.4))
	model.rotation.y = deg_to_rad(float(def.get("model_yaw", 0.0)))
	root.add_child(model)
	_face_camera(root, GOLEM_FROM)
	var rig := str(def.get("rig", ""))
	var anim := RigAnimations.attach_player(model, {"general": RigAnimations.general_of(rig),
			"movement": RigAnimations.movement_of(rig)})
	anim.playback_default_blend_time = BLEND_TIME
	for name: StringName in [GOLEM_IDLE, GOLEM_RUN]:
		if anim.has_animation(name):
			anim.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	_golem = {"root": root, "anim": anim}


## Der Golem erscheint mit einer Explosion, läuft auf die Mauer zu und bleibt mit einem
## Stampfen stehen. Awaitbar; ohne `prepare_golem` sofort fertig.
func raise_golem() -> void:
	if _golem.is_empty():
		return
	var root: Node3D = _golem["root"]
	var anim: AnimationPlayer = _golem["anim"]
	_burst(_ground_at(GOLEM_FROM))
	root.visible = true
	_play(anim, GOLEM_RUN, GOLEM_IDLE)
	var time := GOLEM_FROM.distance_to(GOLEM_TO) / ClozeBoss.RUN_SPEED
	var walk := create_tween()
	walk.tween_method(func(t: float) -> void:
		var at := GOLEM_FROM.lerp(GOLEM_TO, t)
		root.position = _ground_at(at), 0.0, 1.0, time)
	await walk.finished
	if not is_instance_valid(root):
		return
	_play(anim, GOLEM_IDLE, &"")
	shake()


## Der Golem zerplatzt.
func burst_golem() -> void:
	if _golem.is_empty():
		return
	var root: Node3D = _golem["root"]
	_burst(root.position)
	clear_golem()


func clear_golem() -> void:
	if not _golem.is_empty() and is_instance_valid(_golem["root"]):
		(_golem["root"] as Node3D).queue_free()
	_golem = {}


func has_golem() -> bool:
	return not _golem.is_empty()


## Die Kamera bebt einmal (Treffer an der Mauer, Stampfen).
func shake() -> void:
	_shake_left = SHAKE_TIME


func _burst(at: Vector3) -> void:
	var fx := Explosion.new()
	fx.setup(GOLEM_BURST_COLOR, GOLEM_BURST_SCALE, false)
	fx.position = at + Vector3(0.0, 1.5, 0.0)
	add_child(fx)
	shake()


## Alles einmal zeigen, solange der Schleier zu ist (FxWarmup): Monster, Pfeil, Ring, „+XP“
## und mit dem Explosionspfeil seine Glut und der Knall; mit `golem` (Monster-Eintrag) dessen
## Modell und Explosion.
func warm_up(golem: Dictionary = {}) -> void:
	_ring.visible = true
	var arrow := Arrow.new()
	arrow.trail = true
	add_child(arrow)
	arrow.position = _camera_home + Vector3(0.0, -0.5, -4.0)
	var shown: Array[Node3D] = [arrow]
	var xp := XpPopup.new(FxWarmup.GLYPHS)
	xp.fix_on_screen()
	add_child(xp)
	xp.global_position = FxWarmup.point_in_view(_camera, LOOK_AT)
	shown.append(xp)
	if explosive:
		var ember := Arrow.new()
		ember.trail = true
		ember.glowing = true
		var fx := Blast.new()
		for node: Node3D in [ember, fx]:
			add_child(node)
			node.global_position = xp.global_position
			shown.append(node)
	if not golem.is_empty():
		prepare_golem(golem)
		if has_golem():
			var root: Node3D = _golem["root"]
			root.visible = true
			root.global_position = FxWarmup.point_in_view(_camera, LOOK_AT)
		var fx := Explosion.new()
		fx.setup(GOLEM_BURST_COLOR, GOLEM_BURST_SCALE, false)
		add_child(fx)
		fx.global_position = xp.global_position
		shown.append(fx)
	await FxWarmup.frames()
	for node in shown:
		if is_instance_valid(node):
			node.queue_free()
	clear_golem()
	_ring.visible = false
