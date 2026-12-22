class_name DuelStage
extends Node3D
## Der Schlagabtausch des Duell-Mini-Bosses (ADR 0042) als Bild: Champion, Kamera, Karten und
## das eigene Schwert vor der Kamera. Fragen holt er über `next_question`, jede Antwort meldet
## `answered`; buchen tut der Kampf. Die Werkbank (`battle_theme_lab -- --duel`) füttert ihn
## mit Beispielfragen.

## Eine Antwort ist gefallen, in `phase` (PICK oder TYPE). `chosen`: Karte 0–3 oder -1
## (getippt oder zu spät), `typed`: das Getippte, `ms`: Antwortzeit.
signal answered(question: Dictionary, phase: String, correct: bool, chosen: int, typed: String,
		ms: int)
## Der Champion ist gefallen, die Kamera wieder beim Kampf.
signal finished
## Werkbank: „Neu" (Knopf oder N).
signal restart_requested
signal _given(value: Variant)

const MODEL := preload("res://assets/models/monsters/Skeleton_Warrior.glb")
const SWORD := preload("res://assets/models/forge/greatsword.glb")
const SHIELD := preload("res://assets/models/forge/round_shield.glb")
const BLADE := preload("res://assets/models/forge/sword.glb")
const HUD := preload("res://scenes/battle/duel_hud.tscn")
const SLOW_MO_SFX := preload("res://src/battle/slow_mo_sfx.gd")

## Phasen einer Runde: Karte wählen (Verteidigung), Antwort tippen (Angriff).
const PICK := "pick"
const TYPE := "type"

## Größe des Champions gegenüber dem gewöhnlichen Skelett.
const SCALE := 1.4
## Kamera: so weit (m) vor der Festung, so hoch über dem Boden, so weit vor ihr der Champion.
const CAMERA_BACK := 3.0
const EYE := 2.4
const DISTANCE := 6.0
## Blickziel am Champion (m über dem Boden) und Öffnungswinkel der Kamera (Grad).
const LOOK_HEIGHT := 0.9
const FOV := 55.0
## Anflug von der Kamera des Kampfs (s) und Rückflug dorthin (s). Ohne Kamera beginnt er so weit
## (m) über und hinter der Endstellung.
const FLIGHT_TIME := 1.6
const RETURN_FLIGHT := 1.1
const FLIGHT_FROM := Vector3(0.0, 12.0, 8.0)

## Leben des Champions (ADR 0042, Punkt 2).
const HP := 3
## Antwortzeit (s), wenn die Frage keine nennt.
const PICK_TIME := 6.0
const TYPE_TIME := 9.0

const IDLE := &"general/Idle_A"
const HIT := &"general/Hit_A"
const DEATH := &"general/Death_A"
const SPAWN := &"general/Spawn_Ground"
const SWING := &"tools/Chop"
## Hieb (s in der Animation): hier steht das Schwert oben, hier trifft es.
const SWING_APEX := 0.38
const SWING_IMPACT := 0.81
## Ausholen bis oben (s), Tempo des Hiebs danach und des Nachschwungs.
const WINDUP_TIME := 0.7
const SWING_SPEED := 1.6
const FOLLOW_SPEED := 0.4
## Im Hieb springt er so weit (m) auf die Kamera zu, danach zurück (s).
const LUNGE := 1.8
const LUNGE_BACK := 0.5

## Ausweichen in Richtung der gewählten Karte (oben links, oben rechts, unten links, unten
## rechts): Versatz der Kamera (m); sie neigt sich um DODGE_ROLL (rad) in die Richtung.
## Eine falsche Karte kommt nur so weit (Anteil), dann trifft der Hieb.
const DODGES := [Vector3(-1.5, 0.5, 0.0), Vector3(1.5, 0.5, 0.0),
		Vector3(-1.3, -0.6, 0.0), Vector3(1.3, -0.6, 0.0)]
const DODGE_ROLL := 0.18
const MISSED_DODGE := 0.35
const DODGE_TIME := 0.16
const RETURN_TIME := 0.45
## Wackeln beim Treffer (m Bildversatz).
const SHAKE := 0.35

## Waffen im Handknochen. handslot: x längs der Finger, y aus der Handfläche. Das Schwert
## liegt mit der Klinge auf y, der Schild mit oben auf x und der Vorderseite auf y.
## Das Schwert ist um seine Klinge gedreht: beim Ausholen zeigt die Breitseite zur Kamera.
const SWORD_BASIS := Basis(Vector3.UP, PI / 2.0)
const SHIELD_BASIS := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
## Schild heben: Richtungen von Ober- und Unterarm im Skelettraum (vorn +z, links +x).
const BLOCK_UPPER := Vector3(0.35, -0.2, 0.9)
const BLOCK_LOWER := Vector3(-0.85, 0.35, 0.4)
const BLOCK_TIME := 0.12
## Schild in der Ruhehaltung so weit (Skelettraum, vor der Skalierung) nach außen (+x) und
## vorn (+z) vom Handknochen weg, sonst schneidet er in Hüfte und Bein.
const SHIELD_OFFSET := Vector3(0.14, 0.0, 0.12)

## Eigenes Schwert in der Faust am Ende eines Arms: Schulter relativ zur Kamera (m),
## Armlänge (m). Je Haltung [Drehung der Schulter, Drehung des Schwerts in der Faust]
## (rad, Euler); der Arm zeigt ohne Drehung nach vorn, die Klinge nach oben. Die Winkel sind
## so gerechnet, dass Faust und Spitze an festen Bildstellen stehen: Ruhe unten rechts, Spitze
## zur Bildmitte; ausgeholt am rechten Rand, Spitze über dem Bild; der Hieb geht durch die
## Mitte („mid") nach unten links aus dem Bild.
const SHOULDER := Vector3(0.38, -0.45, 0.05)
const ARM := 0.7
const HELD := {
	"rest": [Vector3(0.19, -0.06, 0.0), Vector3(-1.22, 0.0, 0.12)],
	"raised": [Vector3(0.49, -0.2, 0.0), Vector3(-0.76, 0.0, 0.31)],
	"mid": [Vector3(0.43, 0.3, 0.0), Vector3(-1.85, 0.0, 0.91)],
	"cut": [Vector3(0.05, 0.46, 0.0), Vector3(-1.98, 0.0, 0.94)],
	"clang": [Vector3(0.35, 0.35, 0.0), Vector3(-1.72, 0.0, -0.31)],
	# Unter dem Bildrand, von hier wird nach der Landung gezogen.
	"sheathed": [Vector3(-0.9, -0.06, 0.0), Vector3(-1.22, 0.0, 0.12)],
}
## Schwert ziehen nach dem Anflug (s).
const DRAW_TIME := 0.35
## Arm und Faust (m, Farbe).
const SLEEVE_RADIUS := 0.05
const FIST := Vector3(0.09, 0.11, 0.1)
const SLEEVE_COLOR := Color(0.36, 0.24, 0.16)
const FIST_COLOR := Color(0.5, 0.34, 0.2)
## Karten: Einflug (s) aus der Bildmitte (px), danach Schweben (px Ausschlag, rad/s).
const CARD_IN := 0.22
const CARD_FROM := 40.0
const CARD_BOB := Vector2(2.0, 4.0)
const CARD_BOB_SPEED := Vector2(1.3, 1.7)
## Angriff: Abstand (m) zum Champion beim Hieb; Vorstoß (s Spielzeit, in der Zeitlupe
## gedehnt über das Tippen), Rest des Wegs nach der Antwort, Hieb, Rückweg (s).
const REACH := 3.6
const DASH_TIME := 1.2
const CLOSE_TIME := 0.12
const RAISE_TIME := 0.25
const CUT_TIME := 0.12
const BACK_TIME := 0.45

const SPARK_COLOR := Color(1.0, 0.85, 0.55)
const DEFEAT_COLOR := Color(0.75, 0.08, 0.06)
const SWORD_GLOW := Color(1.0, 0.3, 0.15)
## Nach der aufgelösten Wahl blenden Karten und Frage so schnell aus (s).
const FADE_TIME := 0.4
## So lange (s) steht die aufgelöste Wahl, bevor der Hieb weitergeht.
const RESOLVE_TIME := 0.5
## Aufblitzen der gewählten (und bei falscher Wahl der richtigen) Karte: Überhellung der
## Färbung, Größe zu Beginn, Dauer bis zur Ruhe (s).
const FLASH_GAIN := 2.2
const FLASH_SCALE := 1.12
const FLASH_TIME := 0.35
## Schwungspur des eigenen Hiebs (nur bei Treffer): Klinge von–bis (m auf +y des Schwerts),
## höchstens so viele Stützstellen, Farbe, Ausklingen (s).
const TRAIL_FROM := 0.2
const TRAIL_TO := 0.85
const TRAIL_POINTS := 64
## Zwischenstellungen je Bild, damit der schnelle Hieb ein glattes Band gibt.
const TRAIL_STEPS := 8
const TRAIL_COLOR := Color(1.0, 0.95, 0.8, 0.9)
const TRAIL_FADE := 0.3
const RIGHT_TINT := Color(0.55, 1.0, 0.55)
const WRONG_TINT := Color(1.0, 0.45, 0.45)

## Bodenhöhe an (x, z) und z der Festungslinie.
var ground: Callable
var goal_z := 0.0
## Zeitlupe des Kampfs; ohne baut die Stage eine eigene mit Vignette und Woosh (Werkbank).
var slow: SlowMotion
## Werkbank: Festungsleiste und Knopf „Neu" im eigenen HUD. Im Kampf stehen sie in der
## Kopfleiste, und die Stage lässt ihr oben Platz.
var bench := false
## Bildläufe: Antworten in Reihenfolge (true = richtig); leer heißt, der Spieler antwortet.
var autoplay: Array = []
## Wird an markanten Stellen mit einem Namen aufgerufen und abgewartet (Bilder).
var on_moment: Callable
## Leben des Champions.
var hp := HP

var _camera: Camera3D
var _rig: Node3D
var _layer: CanvasLayer
var _hud: Control
var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _sword: Node3D
var _shield: Node3D
var _glow: StandardMaterial3D
var _block: BoneBend
var _shoulder: Node3D
var _held: Node3D
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
## Stützstellen der Spur im Kameraraum: [Fuß, Spitze] je Bild.
var _trail_points: Array = []
var _trail_on := false
## Drehungen von Schulter und Schwert im letzten Bild (für die Zwischenstellungen).
var _trail_last: Array = []
var _trail_alpha := 0.0
var _card_in := 1.0
var _card_time := 0.0
var _mode := ""
var _run := 0
var _left := 0.0
var _limit := 0.0
var _asked_ms := 0
var _waiting := false
var _locked := false
var _return_camera: Camera3D


func _ready() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_hud = HUD.instantiate() as Control
	_layer.add_child(_hud)
	_layer.visible = false
	for i in 4:
		(_cards()[i] as Button).pressed.connect(func() -> void: _give(i))
	_typed().text_submitted.connect(func(text: String) -> void: _give(text))
	(_hud.get_node("%Send") as Button).pressed.connect(func() -> void: _give(_typed().text))
	(_hud.get_node("%Restart") as Control).visible = bench
	(_hud.get_node("%Restart") as Button).pressed.connect(restart_requested.emit)
	(_hud.get_node("%Fortress") as Control).visible = bench
	(_hud.get_node("%HeaderSpace") as Control).visible = not bench
	_rig = Node3D.new()
	add_child(_rig)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_rig.add_child(_camera)
	_shoulder = Node3D.new()
	_shoulder.position = SHOULDER
	_camera.add_child(_shoulder)
	_held = BLADE.instantiate() as Node3D
	_held.position = Vector3(0.0, 0.0, -ARM)
	_shoulder.add_child(_held)
	_build_arm()
	_build_trail()
	_pose_held("rest")
	if slow == null:
		slow = SlowMotion.new()
		var woosh := Node.new()
		woosh.set_script(SLOW_MO_SFX)
		slow.add_child(woosh)
		add_child(slow)
	else:
		# Der Kampf hat seine eigene Vignette.
		(_hud.get_node("%Slow") as Control).visible = false
	_build_champion()
	_model.visible = false


func _process(delta: float) -> void:
	_float_cards(delta)
	_update_trail()
	if not _waiting or _locked:
		return
	# Die Antwortzeit läuft in Echtzeit, auch in der Zeitlupe.
	_left -= delta / maxf(Engine.time_scale, 0.01)
	(_hud.get_node("%Ring") as Control).set("ratio", _left / _limit)
	if _left <= 0.0:
		_give(null)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if bench and key.keycode == KEY_N and not is_typing():
		get_viewport().set_input_as_handled()
		restart_requested.emit()
		return
	if _locked or _mode != "cards":
		return
	var slot := -1
	if key.keycode >= KEY_1 and key.keycode <= KEY_4:
		slot = key.keycode - KEY_1
	elif key.keycode >= KEY_KP_1 and key.keycode <= KEY_KP_4:
		slot = key.keycode - KEY_KP_1
	if slot >= 0:
		get_viewport().set_input_as_handled()
		_give(slot)


## Läuft das Duell (vom Anflug bis zum Rückflug)?
func is_running() -> bool:
	return _layer.visible


## Hat das Eingabefeld des Angriffs den Fokus?
func is_typing() -> bool:
	return _mode == "typed" and _typed().has_focus()


## Sperrt Karten, Eingabe und Uhr (Rückfrage beim Rasten); die Zeit der Antwort ruht.
func set_locked(on: bool) -> void:
	_locked = on
	for card in _cards():
		card.disabled = on
	_typed().editable = not on


## Der Champion steht hier (Boden, vor der Festung).
func boss_spot() -> Vector3:
	var z := goal_z - CAMERA_BACK - DISTANCE
	return Vector3(0.0, ground.call(0.0, z), z)


## Das Duell: Anflug, dann Verteidigung und Angriff im Wechsel, bis der Champion fällt.
## `next_question(phase)` gibt die Frage der Phase oder {} (die Phase fällt aus):
## { prompt, type (Wortart), seconds, options und answer (PICK) bzw. accepted (TYPE) }.
## `judge(question, typed)` wertet einen Angriff. Endet mit `finished`, außer nach `stop`.
func run(next_question: Callable, judge: Callable, lives := HP) -> void:
	_run += 1
	var run_id := _run
	_reset(lives)
	await _arrive(run_id)
	var turn := 0
	var skipped := 0
	while _run == run_id and hp > 0 and skipped < 2:
		var phase := PICK if turn % 2 == 0 else TYPE
		var question: Dictionary = next_question.call(phase)
		turn += 1
		if question.is_empty():
			skipped += 1
			continue
		skipped = 0
		if phase == PICK:
			await _defend(run_id, question)
		else:
			await _attack(run_id, question, judge)
	if _run != run_id:
		return
	if hp <= 0:
		await _defeat(run_id)
	if _run != run_id:
		return
	await _leave(run_id)
	if _run == run_id:
		finished.emit()


## Bricht das Duell sofort ab (Rasten, Festung gefallen, Wellenende): nichts wird mehr
## gemeldet, die Kamera des Kampfs gilt wieder.
func stop() -> void:
	_run += 1
	_waiting = false
	_locked = false
	slow.stop()
	_show_input("")
	_layer.visible = false
	_model.visible = false
	if _return_camera != null and is_instance_valid(_return_camera):
		_return_camera.make_current()
	_return_camera = null


func _reset(lives: int) -> void:
	_waiting = false
	_locked = false
	hp = lives
	_model.visible = true
	_block.influence = 0.0
	_glow.albedo_color.a = 0.0
	slow.stop()
	_pose_held("sheathed")
	_shoulder.visible = false
	_trail_on = false
	_trail_alpha = 0.0
	_show_input("")
	_set_prompt("")
	(_hud.get_node("%PromptRow") as Control).modulate.a = 0.0
	(_hud.get_node("%BossHp") as ProgressBar).max_value = HP
	_update_bar()
	_layer.visible = true


## Was FxWarmup vorab zeichnet: Champion mit Waffen, das eigene Schwert und die Materialien
## von Glühen und Schwungspur.
static func specimens() -> Array[Node3D]:
	var champion := MODEL.instantiate() as Node3D
	champion.scale = Vector3.ONE * SCALE
	for scene in [SWORD, SHIELD]:
		champion.add_child((scene as PackedScene).instantiate())
	var blade := BLADE.instantiate() as Node3D
	blade.position = Vector3(1.0, 0.0, 0.0)
	var trail := MeshInstance3D.new()
	trail.mesh = QuadMesh.new()
	trail.material_override = _trail_material()
	var glow := MeshInstance3D.new()
	glow.mesh = BoxMesh.new()
	glow.material_override = _glow_material()
	glow.position = Vector3(-1.0, 0.0, 0.0)
	return [champion, blade, trail, glow]


static func _trail_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	return mat


static func _glow_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(SWORD_GLOW, 0.0)
	return mat


## Werkbank: Stand der Festung im eigenen HUD (0..1).
func set_fortress(ratio: float) -> void:
	(_hud.get_node("%FortressHp") as ProgressBar).value = ratio * 100.0


## Ärmel von der Schulter zur Hand, Faust um den Griff.
func _build_arm() -> void:
	var sleeve := CylinderMesh.new()
	sleeve.top_radius = SLEEVE_RADIUS * 0.85
	sleeve.bottom_radius = SLEEVE_RADIUS
	sleeve.height = ARM
	sleeve.radial_segments = 6
	sleeve.rings = 1
	sleeve.material = _flat(SLEEVE_COLOR)
	var arm := MeshInstance3D.new()
	arm.mesh = sleeve
	arm.rotation.x = -PI / 2.0
	arm.position = Vector3(0.0, 0.0, -ARM / 2.0)
	_shoulder.add_child(arm)
	var box := BoxMesh.new()
	box.size = FIST
	box.material = _flat(FIST_COLOR)
	var fist := MeshInstance3D.new()
	fist.mesh = box
	_held.add_child(fist)


func _build_trail() -> void:
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.material_override = _trail_material()
	_camera.add_child(_trail)


## Hängt die aktuelle Klinge an und zeichnet das Band neu: hinten durchsichtig, vorn hell,
## zur Spitze hin voller als am Fuß.
func _update_trail() -> void:
	if _trail_on:
		var now := [_shoulder.rotation, _held.rotation]
		var last: Array = now if _trail_last.is_empty() else _trail_last
		for step in range(1, TRAIL_STEPS + 1):
			var t := float(step) / TRAIL_STEPS
			# Wie im Baum: Schulter an der Kamera, Schwert am Ende des Arms.
			var to_cam := Transform3D(Basis.from_euler(Vector3(last[0]).lerp(now[0], t)), SHOULDER) \
					* Transform3D(Basis.from_euler(Vector3(last[1]).lerp(now[1], t)), Vector3(0.0, 0.0, -ARM))
			_trail_points.append([to_cam * Vector3(0.0, TRAIL_FROM, 0.0), to_cam * Vector3(0.0, TRAIL_TO, 0.0)])
		_trail_last = now
		while _trail_points.size() > TRAIL_POINTS:
			_trail_points.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail_points.size() < 2 or _trail_alpha <= 0.0:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _trail_points.size()
	for i in n:
		var k := float(i) / float(n - 1)
		var ink := TRAIL_COLOR
		ink.a *= k * _trail_alpha
		_trail_mesh.surface_set_color(Color(ink, ink.a * 0.2))
		_trail_mesh.surface_add_vertex(_trail_points[i][0])
		_trail_mesh.surface_set_color(ink)
		_trail_mesh.surface_add_vertex(_trail_points[i][1])
	_trail_mesh.surface_end()


func _start_trail() -> void:
	_trail_points.clear()
	_trail_last = []
	_trail_alpha = 1.0
	_trail_on = true


func _end_trail() -> void:
	_trail_on = false
	create_tween().tween_property(self, "_trail_alpha", 0.0, TRAIL_FADE)


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat


func _build_champion() -> void:
	_model = MODEL.instantiate() as Node3D
	_model.scale = Vector3.ONE * SCALE
	add_child(_model)
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_sword = _hold("handslot.r", SWORD, SWORD_BASIS)
	_shield = _hold("handslot.l", SHIELD, SHIELD_BASIS)
	_glow = _glow_material()
	for mi in _sword.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _glow
	_anim = RigAnimations.attach_player(_model, {"general": RigAnimations.general(),
			"tools": RigAnimations.tools()})
	_anim.playback_default_blend_time = 0.15
	# Wie bei den Monstern (Monster._setup_animation): Idle läuft überall als Schleife.
	_anim.get_animation(IDLE).loop_mode = Animation.LOOP_LINEAR
	_anim.play(IDLE)
	_anim.seek(0.0, true)
	_skeleton.force_update_all_bone_transforms()
	var slot := _skeleton.get_bone_global_pose(_skeleton.find_bone("handslot.l")).basis.orthonormalized()
	_shield.position = slot.inverse() * SHIELD_OFFSET
	_block = BoneBend.new()
	_block.bends = _block_bends()
	_block.influence = 0.0
	_skeleton.add_child(_block)
	_anim.animation_finished.connect(func(anim_name: StringName) -> void:
		if anim_name in [SPAWN, HIT]:
			_anim.play(IDLE))


func _hold(bone: String, scene: PackedScene, basis: Basis) -> Node3D:
	var slot := BoneAttachment3D.new()
	slot.bone_name = bone
	_skeleton.add_child(slot)
	var item := scene.instantiate() as Node3D
	item.basis = basis
	slot.add_child(item)
	return item


## Zusatzdrehungen (BoneBend, je im Raum des Knochens) aus der Ruhehaltung des linken Arms:
## Oberarm nach BLOCK_UPPER, Unterarm nach BLOCK_LOWER, Hand so, dass der Schild nach vorn
## schaut. Eine Drehung R im Skelettraum ist im Knochenraum G⁻¹·R·G.
func _block_bends() -> Dictionary:
	var pose := func(bone: String) -> Basis:
		return _skeleton.get_bone_global_pose(_skeleton.find_bone(bone)).basis.orthonormalized()
	var upper: Basis = pose.call("upperarm.l")
	var lower: Basis = pose.call("lowerarm.l")
	var hand: Basis = pose.call("hand.l")
	var slot: Basis = pose.call("handslot.l")
	var r1 := Basis(Quaternion(upper.y.normalized(), BLOCK_UPPER.normalized()))
	var lower1 := r1 * lower
	var r2 := Basis(Quaternion(lower1.y.normalized(), BLOCK_LOWER.normalized()))
	var hand2 := r2 * r1 * hand
	# handslot x nach oben, y nach vorn (SHIELD_BASIS): der Schild steht vor der Brust.
	var want := Basis(Vector3.UP, Vector3.BACK, Vector3.UP.cross(Vector3.BACK))
	var r3 := want * (r2 * r1 * slot).inverse()
	return {
		"upperarm.l": (upper.inverse() * r1 * upper).get_euler(),
		"lowerarm.l": (lower1.inverse() * r2 * lower1).get_euler(),
		"hand.l": (hand2.inverse() * r3 * hand2).get_euler(),
	}


func _camera_spot() -> Vector3:
	var z := goal_z - CAMERA_BACK
	return Vector3(0.0, ground.call(0.0, z) + EYE, z)


## Der Champion steigt aus dem Boden, die Kamera fliegt von der des Kampfs zu ihm.
func _arrive(run_id: int) -> void:
	_model.position = boss_spot()
	var focus := boss_spot() + Vector3.UP * LOOK_HEIGHT
	_rig.position = _camera_spot()
	_rig.look_at(focus)
	_camera.position = Vector3.ZERO
	_camera.rotation = Vector3.ZERO
	var end := _rig.global_transform
	_return_camera = get_viewport().get_camera_3d()
	if _return_camera != null and _return_camera != _camera:
		_rig.global_transform = _return_camera.global_transform
		_camera.fov = _return_camera.fov
	else:
		_return_camera = null
		_rig.position = _camera_spot() + FLIGHT_FROM
		_rig.look_at(focus)
	_camera.make_current()
	_anim.play(SPAWN)
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_rig, "global_transform", end, FLIGHT_TIME)
	tw.parallel().tween_property(_camera, "fov", FOV, FLIGHT_TIME)
	await tw.finished
	if _run != run_id:
		return
	_shoulder.visible = true
	Sfx.play(&"duel_dodge")
	await _wield("rest", DRAW_TIME).finished
	if _run == run_id:
		await _moment("arrive")


## Zurück zur Kamera des Kampfs.
func _leave(run_id: int) -> void:
	_show_input("")
	_layer.visible = false
	_shoulder.visible = false
	if _return_camera == null or not is_instance_valid(_return_camera):
		return
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_rig, "global_transform", _return_camera.global_transform, RETURN_FLIGHT)
	tw.parallel().tween_property(_camera, "fov", _return_camera.fov, RETURN_FLIGHT)
	await tw.finished
	if _run != run_id:
		return
	_return_camera.make_current()
	_return_camera = null


## Der Champion holt aus und hält oben; die richtige Karte weicht dem Hieb aus.
func _defend(run_id: int, q: Dictionary) -> void:
	_set_prompt(str(q.get("prompt", "")), WordTypePalette.color_for(str(q.get("type", ""))))
	_anim.play(SWING, 0.1)
	_anim.speed_scale = SWING_APEX / WINDUP_TIME
	await _wait(WINDUP_TIME)
	if _run != run_id:
		return
	_anim.speed_scale = 0.0
	Sfx.play(&"spell_thunder_windup")
	var pulse := create_tween().set_loops()
	pulse.tween_property(_glow, "albedo_color:a", 0.9, 0.35)
	pulse.tween_property(_glow, "albedo_color:a", 0.15, 0.35)
	var answer := int(q.get("answer", 0))
	_show_input("cards", q.get("options", []))
	var chosen: Variant = await _ask(run_id, "telegraph", float(q.get("seconds", PICK_TIME)),
			func(right: bool) -> Variant: return answer if right else (answer + 1) % 4)
	if _run != run_id:
		pulse.kill()
		return
	var right: bool = chosen != null and int(chosen) == answer
	answered.emit(q, PICK, right, -1 if chosen == null else int(chosen), "", _answer_ms())
	_mark_cards(answer, chosen)
	await _wait(RESOLVE_TIME, true)
	if _run != run_id:
		pulse.kill()
		return
	_fade_input()
	Sfx.play(&"duel_swing")
	_anim.speed_scale = SWING_SPEED
	var to_impact := (SWING_IMPACT - SWING_APEX) / SWING_SPEED
	var spot := boss_spot()
	var lunge := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lunge.tween_property(_model, "position", spot + Vector3(0.0, 0.0, LUNGE), to_impact)
	if chosen != null:
		await _wait(maxf(to_impact - DODGE_TIME, 0.0))
		_dodge(DODGES[int(chosen)] * (1.0 if right else MISSED_DODGE))
		Sfx.play(&"duel_dodge")
		await _wait(minf(DODGE_TIME, to_impact))
	else:
		await _wait(to_impact)
	pulse.kill()
	_glow.albedo_color.a = 0.0
	if _run != run_id:
		return
	_anim.speed_scale = FOLLOW_SPEED
	if right:
		_spark(_sword.global_transform * Vector3(0.0, 1.2, 0.0), 0.15)
		await _moment("dodge")
	else:
		Sfx.play(&"fortress_hit")
		_shake(SHAKE)
		_flash()
		await _moment("hit")
	await _wait(0.3)
	_anim.speed_scale = 1.0
	_anim.play(IDLE, 0.3)
	var back := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	back.tween_property(_model, "position", spot, LUNGE_BACK)
	await _wait(0.7)


## Getippt, während die Kamera in Zeitlupe vorstürmt: richtig trifft das Schwert, falsch
## oder zu spät fängt es der Schild.
func _attack(run_id: int, q: Dictionary, judge: Callable) -> void:
	_set_prompt(str(q.get("prompt", "")), WordTypePalette.color_for(str(q.get("type", ""))))
	_show_input("typed")
	_wield("raised", RAISE_TIME)
	slow.hold_open()
	var home := _rig.position
	var z := boss_spot().z + REACH
	var strike := Vector3(0.0, ground.call(0.0, z) + EYE, z)
	var dash := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	dash.tween_property(_rig, "position", strike, DASH_TIME)
	var accepted: Array = q.get("accepted", [""])
	var typed: Variant = await _ask(run_id, "typing", float(q.get("seconds", TYPE_TIME)),
			func(right: bool) -> Variant: return str(accepted[0]) if right else "?")
	slow.stop()
	dash.kill()
	if _run != run_id:
		return
	var text := "" if typed == null else str(typed)
	var right := typed != null and bool(judge.call(q, text))
	answered.emit(q, TYPE, right, -1, text, _answer_ms())
	_show_input("")
	if not right:
		create_tween().tween_property(_block, "influence", 1.0, BLOCK_TIME)
	var close := create_tween()
	close.tween_property(_rig, "position", strike, CLOSE_TIME)
	await close.finished
	if _run != run_id:
		return
	if right:
		_start_trail()
		Sfx.play(&"duel_slash_hit")
		await _wield("mid", CUT_TIME * 0.5).finished
		_spark(_chest().lerp(_camera.global_position, 0.15), 0.3)
		_anim.play(HIT, 0.05)
		hp -= 1
		_update_bar()
		await _moment("slash_hit")
		await _wield("cut", CUT_TIME * 0.5).finished
		_end_trail()
	else:
		await _wield("clang", CUT_TIME * 0.6).finished
		Sfx.play(&"duel_shield_clang")
		_spark(_shield.global_position.lerp(_camera.global_position, 0.15), 0.3)
		_shake(0.4)
		await _moment("block")
		await _wield("raised", 0.15).finished
	if _run != run_id:
		return
	await _wait(0.25)
	var back := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	back.tween_property(_rig, "position", home, BACK_TIME)
	_wield("rest", BACK_TIME)
	if not right:
		create_tween().tween_property(_block, "influence", 0.0, 0.3)
	await _wait(0.7)


func _defeat(run_id: int) -> void:
	_set_prompt("Besiegt!")
	_anim.play(DEATH, 0.1)
	await _wait(0.9)
	if _run != run_id:
		return
	var fx := Explosion.new()
	fx.setup(DEFEAT_COLOR, 1.3)
	add_child(fx)
	fx.global_position = _model.global_position
	_model.visible = false
	Sfx.play(&"monster_kill")
	await _moment("defeated")
	await _wait(0.6)


## Wartet auf eine Antwort oder das Ende der Zeit (dann null). Im Bildlauf antwortet
## `pick(richtig)` nach einer Sekunde.
func _ask(run_id: int, moment: String, seconds: float, pick: Callable) -> Variant:
	_limit = maxf(seconds, 0.1)
	_left = _limit
	_asked_ms = Time.get_ticks_msec()
	_waiting = true
	(_hud.get_node("%Ring") as Control).set("ratio", 1.0)
	if not autoplay.is_empty():
		var value: Variant = pick.call(bool(autoplay.pop_front()))
		await get_tree().create_timer(1.0, true, false, true).timeout
		if _run != run_id:
			return null
		if value is String:
			_typed().text = value
		await _moment(moment)
		_give(value)
		return value
	return await _given


func _give(value: Variant) -> void:
	if not _waiting or (_locked and value != null):
		return
	_waiting = false
	_given.emit(value)


func _answer_ms() -> int:
	return Time.get_ticks_msec() - _asked_ms


## Oben links, oben rechts, unten links, unten rechts (Tasten 1–4).
func _cards() -> Array[Button]:
	var cards: Array[Button] = []
	for i in 4:
		cards.append(_hud.get_node("%%Answer%d" % (i + 1)) as Button)
	return cards


func _typed() -> LineEdit:
	return _hud.get_node("%Typed") as LineEdit


## "cards" mit `options`, "typed" oder "" für keine Eingabe.
func _show_input(mode: String, options: Array = []) -> void:
	_mode = mode
	var cards := _cards()
	for i in cards.size():
		var card := cards[i]
		card.modulate = Color.WHITE
		card.scale = Vector2.ONE
		card.visible = mode == "cards" and i < options.size()
		if card.visible:
			card.text = "%d  %s" % [i + 1, options[i]]
	if mode == "cards":
		_card_in = 0.0
		create_tween().tween_property(self, "_card_in", 1.0, CARD_IN) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var row := _hud.get_node("%TypeRow") as Control
	row.visible = mode == "typed"
	var line := _typed()
	line.text = ""
	if row.visible:
		line.grab_focus()
	else:
		line.release_focus()
	(_hud.get_node("%Ring") as Control).visible = mode != ""
	(_hud.get_node("%PromptRow") as Control).modulate.a = 1.0 if mode != "" else 0.0


## Blendet Karten und Frage aus und räumt danach ab, damit der Blick frei ist.
func _fade_input() -> void:
	var parts: Array[CanvasItem] = [_hud.get_node("Margin/Root/Middle") as CanvasItem,
			_hud.get_node("%PromptRow") as CanvasItem]
	var tw := create_tween().set_parallel()
	for part in parts:
		tw.tween_property(part, "modulate:a", 0.0, FADE_TIME)
	await tw.finished
	parts[0].modulate.a = 1.0
	if _mode == "cards":
		_show_input("")
	else:
		parts[1].modulate.a = 1.0 if _mode != "" else 0.0


func _mark_cards(answer: int, chosen: Variant) -> void:
	var cards := _cards()
	if answer >= 0 and answer < cards.size():
		_flash_card(cards[answer], RIGHT_TINT)
	if chosen == null or int(chosen) != answer:
		Sfx.play(&"wrong_answer")
	if chosen != null and int(chosen) != answer:
		_flash_card(cards[int(chosen)], WRONG_TINT)


func _flash_card(card: Control, tint: Color) -> void:
	card.pivot_offset = card.size / 2.0
	card.modulate = Color(tint * FLASH_GAIN, 1.0)
	card.scale = Vector2.ONE * FLASH_SCALE
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate", tint, FLASH_TIME)
	tw.tween_property(card, "scale", Vector2.ONE, FLASH_TIME)


## Mit `color` wie das Wortschild am Monster: Rand in der Wortartfarbe, Schrift aufgehellt;
## ohne (Weiß) schlicht.
func _set_prompt(text: String, color := Color.WHITE) -> void:
	var label := _hud.get_node("%Prompt") as Label
	label.text = text
	label.self_modulate = color.lerp(Color.WHITE, WordPlate.TEXT_LIGHTEN)
	(_hud.get_node("%PromptPlate") as Control).self_modulate = color
	(_hud.get_node("%PromptRow") as Control).modulate.a = 1.0


func _update_bar() -> void:
	(_hud.get_node("%BossHp") as ProgressBar).value = hp


func _chest() -> Vector3:
	var bone := _skeleton.find_bone("chest")
	if bone < 0:
		return _model.global_position + Vector3.UP * LOOK_HEIGHT
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


func _dodge(offset: Vector3) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_camera, "position", offset, DODGE_TIME)
	tw.parallel().tween_property(_camera, "rotation:z", -signf(offset.x) * DODGE_ROLL, DODGE_TIME)
	tw.tween_interval(0.25)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_camera, "position", Vector3.ZERO, RETURN_TIME)
	tw.parallel().tween_property(_camera, "rotation:z", 0.0, RETURN_TIME)


func _shake(strength: float) -> void:
	var tw := create_tween()
	for i in 8:
		var k := strength * (1.0 - i / 8.0)
		tw.tween_property(_camera, "h_offset", randf_range(-k, k), 0.04)
		tw.parallel().tween_property(_camera, "v_offset", randf_range(-k, k), 0.04)
	tw.tween_property(_camera, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(_camera, "v_offset", 0.0, 0.05)


## Einflug zur Ecke und Schweben; Echtzeit, damit die Zeitlupe es nicht anhält.
func _float_cards(delta: float) -> void:
	_card_time += delta / maxf(Engine.time_scale, 0.01)
	var cards := _cards()
	for i in cards.size():
		var toward_center := Vector2(1.0 if i % 2 == 0 else -1.0, 1.0 if i < 2 else -1.0)
		var phase := i * 1.9
		var bob := Vector2(cos(_card_time * CARD_BOB_SPEED.x + phase) * CARD_BOB.x,
				sin(_card_time * CARD_BOB_SPEED.y + phase) * CARD_BOB.y)
		cards[i].position = toward_center * CARD_FROM * (1.0 - _card_in) + bob
		if _card_in < 1.0:
			cards[i].modulate.a = clampf(_card_in * 1.5, 0.0, 1.0)


func _pose_held(pose: String) -> void:
	_shoulder.rotation = HELD[pose][0]
	_held.rotation = HELD[pose][1]


## Die Schulter dreht, das Schwert folgt auf dem Bogen des Arms.
func _wield(pose: String, seconds: float) -> Tween:
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_shoulder, "rotation", HELD[pose][0], seconds)
	tw.parallel().tween_property(_held, "rotation", HELD[pose][1], seconds)
	return tw


func _flash() -> void:
	var mat := (_hud.get_node("Flash") as CanvasItem).material as ShaderMaterial
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("strength", v), 1.0, 0.0, 0.6)


func _spark(at: Vector3, size: float) -> void:
	var fx := Explosion.new()
	fx.setup(SPARK_COLOR, size, false)
	add_child(fx)
	# Explosion setzt ihren Kern 1 m über den Ursprung.
	fx.global_position = at - Vector3.UP


## `real`: in Echtzeit, unabhängig von der Zeitlupe.
func _wait(seconds: float, real := false) -> void:
	await get_tree().create_timer(seconds, false, false, real).timeout


func _moment(moment: String) -> void:
	if on_moment.is_valid():
		await on_moment.call(moment)
