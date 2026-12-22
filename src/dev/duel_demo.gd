extends Node3D
## Entwurf eines Duell-Mini-Bosses für die Werkbank (battle_theme_lab -- --duel), ohne
## Lernstand, Buchung und Spur, mit erfundenen Fragen. Der Champion holt aus, eine von vier
## Karten weicht aus; dann trifft eine getippte Antwort ihn mit einem Pfeil, eine falsche
## fängt sein Schild. Die Kamera ist der Blick von der Mauer, eine Figur gibt es nicht.

signal _answered(value: Variant)

const MODEL := preload("res://assets/models/monsters/Skeleton_Warrior.glb")
const SWORD := preload("res://assets/models/forge/greatsword.glb")
const SHIELD := preload("res://assets/models/forge/round_shield.glb")
const HUD := preload("res://scenes/dev/duel_hud.tscn")

## Größe des Champions gegenüber dem gewöhnlichen Skelett.
const SCALE := 1.4
## Kamera: so weit (m) vor der Festung, so hoch über dem Boden, so weit vor ihr der Champion.
const CAMERA_BACK := 3.0
const EYE := 2.4
const DISTANCE := 6.0
## Blickziel am Champion (m über dem Boden) und Öffnungswinkel der Kamera (Grad).
const LOOK_HEIGHT := 0.9
const FOV := 55.0
## Anflug vom Iso-Bild herunter: Start relativ zur Endstellung (m) und Dauer (s).
const FLIGHT_FROM := Vector3(0.0, 12.0, 8.0)
const FLIGHT_TIME := 1.6

## Treffer bis zum Sieg, Leben der Festung und was ein Schlag davon nimmt.
const HP := 3
const FORTRESS_HP := 100.0
const HIT_DAMAGE := 25.0
## Antwortzeit (s): Karte wählen, Antwort tippen.
const DEFEND_TIME := 6.0
const ATTACK_TIME := 9.0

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

## Ausweichen: Versatz (m) und Neigung (rad) der Kamera, hin und zurück (s).
const DODGE := Vector3(1.6, -0.35, 0.0)
const DODGE_ROLL := 0.18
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

## Pfeil: Abschuss relativ zur Kamera (m), Bogenhöhe (m), Flugzeit (s).
const ARROW_FROM := Vector3(0.35, -0.45, -0.8)
const ARROW_LIFT := 0.15
const ARROW_TIME := 0.32

const SPARK_COLOR := Color(1.0, 0.85, 0.55)
const DEFEAT_COLOR := Color(0.75, 0.08, 0.06)
const SWORD_GLOW := Color(1.0, 0.3, 0.15)
const RIGHT_TINT := Color(0.55, 1.0, 0.55)
const WRONG_TINT := Color(1.0, 0.45, 0.45)

## Erfundene Fragen; einzelne Wörter.
const DEFEND := [
	{"prompt": "go → Simple Past", "options": ["went", "goed", "gone", "wented"], "answer": 0},
	{"prompt": "see → Past Participle", "options": ["saw", "seen", "seed", "sawn"], "answer": 1},
	{"prompt": "write → Simple Past", "options": ["writed", "written", "wrote", "writ"], "answer": 2},
]
const ATTACK := [
	{"prompt": "Haus", "accepted": ["house"]},
	{"prompt": "Baum", "accepted": ["tree"]},
	{"prompt": "Burg", "accepted": ["castle"]},
]

## Bodenhöhe an (x, z) und z der Festungslinie, von der Werkbank.
var ground: Callable
var goal_z := 0.0
## Bildläufe: Antworten in Reihenfolge (true = richtig); leer heißt, der Spieler antwortet.
var autoplay: Array = []
## Wird an markanten Stellen mit einem Namen aufgerufen und abgewartet (Bilder).
var on_moment: Callable

var _camera: Camera3D
var _rig: Node3D
var _hud: Control
var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _sword: Node3D
var _shield: Node3D
var _glow: StandardMaterial3D
var _block: BoneBend
var _boss_hp := HP
var _fortress_hp := FORTRESS_HP
var _run := 0
var _left := 0.0
var _limit := 0.0
var _waiting := false
var _question: Dictionary = {}


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = HUD.instantiate() as Control
	layer.add_child(_hud)
	for i in 4:
		var card := _cards().get_child(i) as Button
		card.pressed.connect(func() -> void: _answer(i))
	(_hud.get_node("%Answer") as LineEdit).text_submitted.connect(func(text: String) -> void: _answer(text))
	(_hud.get_node("%Send") as Button).pressed.connect(func() -> void:
		_answer((_hud.get_node("%Answer") as LineEdit).text))
	(_hud.get_node("%Restart") as Button).pressed.connect(start)
	_rig = Node3D.new()
	add_child(_rig)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_rig.add_child(_camera)
	_build_champion()


func _process(delta: float) -> void:
	if not _waiting:
		return
	_left -= delta
	(_hud.get_node("%Ring") as Control).set("ratio", _left / _limit)
	if _left <= 0.0:
		_answer(null)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode == KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if key.keycode == KEY_N:
		start()
	elif key.keycode >= KEY_1 and key.keycode <= KEY_4 and _cards().visible:
		_answer(key.keycode - KEY_1)


## Von vorn: Anflug, dann Abwehr und Angriff im Wechsel, bis einer fällt.
func start() -> void:
	_run += 1
	var run := _run
	_waiting = false
	_boss_hp = HP
	_fortress_hp = FORTRESS_HP
	_model.visible = true
	_block.influence = 0.0
	_glow.albedo_color.a = 0.0
	_show_input("")
	_update_bars()
	await _arrive(run)
	var turn := 0
	while _run == run and _boss_hp > 0 and _fortress_hp > 0.0:
		if turn % 2 == 0:
			await _defend(run, DEFEND[(turn / 2) % DEFEND.size()])
		else:
			await _attack(run, ATTACK[(turn / 2) % ATTACK.size()])
		turn += 1
	if _run != run:
		return
	if _boss_hp <= 0:
		await _defeat(run)
	else:
		_set_prompt("Die Festung ist gefallen")
		await _moment("fallen")


func _build_champion() -> void:
	_model = MODEL.instantiate() as Node3D
	_model.scale = Vector3.ONE * SCALE
	add_child(_model)
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_sword = _hold("handslot.r", SWORD, SWORD_BASIS)
	_shield = _hold("handslot.l", SHIELD, SHIELD_BASIS)
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_color = Color(SWORD_GLOW, 0.0)
	for mi in _sword.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _glow
	_anim = RigAnimations.attach_player(_model, {"general": RigAnimations.general(),
			"tools": RigAnimations.tools()})
	_anim.playback_default_blend_time = 0.15
	_anim.get_animation(IDLE).loop_mode = Animation.LOOP_LINEAR
	_anim.play(IDLE)
	_anim.seek(0.0, true)
	_skeleton.force_update_all_bone_transforms()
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


func _boss_spot() -> Vector3:
	var z := goal_z - CAMERA_BACK - DISTANCE
	return Vector3(0.0, ground.call(0.0, z), z)


func _arrive(run: int) -> void:
	_model.position = _boss_spot()
	var focus := _boss_spot() + Vector3.UP * LOOK_HEIGHT
	_rig.position = _camera_spot()
	_rig.look_at(focus)
	_camera.position = Vector3.ZERO
	_camera.rotation = Vector3.ZERO
	var end := _rig.global_transform
	_rig.position = _camera_spot() + FLIGHT_FROM
	_rig.look_at(focus)
	_camera.make_current()
	_anim.play(SPAWN)
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_rig, "global_transform", end, FLIGHT_TIME)
	await tw.finished
	if _run == run:
		await _moment("arrive")


## Der Champion holt aus und hält oben; die richtige Karte weicht dem Hieb aus.
func _defend(run: int, q: Dictionary) -> void:
	_set_prompt(str(q["prompt"]))
	_anim.play(SWING, 0.1)
	_anim.speed_scale = SWING_APEX / WINDUP_TIME
	await _wait(WINDUP_TIME)
	if _run != run:
		return
	_anim.speed_scale = 0.0
	var pulse := create_tween().set_loops()
	pulse.tween_property(_glow, "albedo_color:a", 0.9, 0.35)
	pulse.tween_property(_glow, "albedo_color:a", 0.15, 0.35)
	_show_input("cards", q["options"])
	var chosen: Variant = await _ask(run, "telegraph", DEFEND_TIME,
			func(right: bool) -> Variant: return int(q["answer"]) if right else (int(q["answer"]) + 1) % 4)
	if _run != run:
		pulse.kill()
		return
	var right: bool = chosen != null and int(chosen) == int(q["answer"])
	_mark_cards(int(q["answer"]), chosen)
	_anim.speed_scale = SWING_SPEED
	var to_impact := (SWING_IMPACT - SWING_APEX) / SWING_SPEED
	var spot := _boss_spot()
	var lunge := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lunge.tween_property(_model, "position", spot + Vector3(0.0, 0.0, LUNGE), to_impact)
	if right:
		await _wait(maxf(to_impact - DODGE_TIME, 0.0))
		_dodge()
		await _wait(minf(DODGE_TIME, to_impact))
	else:
		await _wait(to_impact)
	pulse.kill()
	_glow.albedo_color.a = 0.0
	if _run != run:
		return
	_anim.speed_scale = FOLLOW_SPEED
	if right:
		_spark(_sword.global_transform * Vector3(0.0, 1.2, 0.0), 0.15)
		await _moment("dodge")
	else:
		_fortress_hp -= HIT_DAMAGE
		_update_bars()
		_shake()
		_flash()
		await _moment("hit")
	await _wait(0.3)
	_anim.speed_scale = 1.0
	_anim.play(IDLE, 0.3)
	var back := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	back.tween_property(_model, "position", spot, LUNGE_BACK)
	_show_input("")
	await _wait(0.7)


## Getippt: richtig trifft der Pfeil, falsch oder zu spät fängt ihn der Schild.
func _attack(run: int, q: Dictionary) -> void:
	_set_prompt(str(q["prompt"]))
	_show_input("typed")
	var typed: Variant = await _ask(run, "typing", ATTACK_TIME,
			func(right: bool) -> Variant: return str(q["accepted"][0]) if right else "hause")
	if _run != run:
		return
	var right := typed != null and Array(q["accepted"]).has(str(typed).strip_edges().to_lower())
	_show_input("")
	if not right:
		var lift := create_tween()
		lift.tween_property(_block, "influence", 1.0, BLOCK_TIME)
		await lift.finished
	var arrow := Arrow.new()
	arrow.trail = true
	add_child(arrow)
	arrow.global_position = _camera.global_transform * ARROW_FROM
	var target := _chest() if right else _shield.global_position
	arrow.look_at(target)
	await arrow.fly(target, ARROW_LIFT, ARROW_TIME)
	if _run != run:
		arrow.queue_free()
		return
	if right:
		# Der Pfeil steckt kurz, dann ist er weg.
		arrow.create_tween().tween_callback(arrow.queue_free).set_delay(0.25)
		_spark(target.lerp(_camera.global_position, 0.1), 0.5)
		_anim.play(HIT, 0.05)
		_boss_hp -= 1
		_update_bars()
		await _moment("arrow_hit")
	else:
		_spark(target, 0.3)
		var fall := arrow.create_tween()
		fall.tween_property(arrow, "global_position", Vector3(target.x + 0.6,
				ground.call(target.x, target.z), target.z + 1.2), 0.4)
		fall.parallel().tween_property(arrow, "rotation:x", arrow.rotation.x - 2.5, 0.4)
		fall.tween_callback(arrow.stick)
		await _moment("block")
		await _wait(0.4)
		var lower := create_tween()
		lower.tween_property(_block, "influence", 0.0, 0.3)
	await _wait(0.7)


func _defeat(run: int) -> void:
	_set_prompt("Besiegt!")
	_anim.play(DEATH, 0.1)
	await _wait(0.9)
	if _run != run:
		return
	var fx := Explosion.new()
	fx.setup(DEFEAT_COLOR, 1.3)
	add_child(fx)
	fx.global_position = _model.global_position
	_model.visible = false
	await _moment("defeated")


## Wartet auf eine Antwort oder das Ende der Zeit (dann null). Im Bildlauf antwortet
## `pick(richtig)` nach einer Sekunde.
func _ask(run: int, moment: String, seconds: float, pick: Callable) -> Variant:
	_limit = seconds
	_left = seconds
	_waiting = true
	if not autoplay.is_empty():
		var value: Variant = pick.call(bool(autoplay.pop_front()))
		await _wait(1.0)
		if _run != run:
			return null
		if value is String:
			(_hud.get_node("%Answer") as LineEdit).text = value
		await _moment(moment)
		_answer(value)
		return value
	return await _answered


func _answer(value: Variant) -> void:
	if not _waiting:
		return
	_waiting = false
	_answered.emit(value)


func _cards() -> Control:
	return _hud.get_node("%Answers") as Control


## "cards" mit `options`, "typed" oder "" für keine Eingabe.
func _show_input(mode: String, options: Array = []) -> void:
	var cards := _cards()
	cards.visible = mode == "cards"
	for i in cards.get_child_count():
		var card := cards.get_child(i) as Button
		card.modulate = Color.WHITE
		card.visible = i < options.size()
		if card.visible:
			card.text = "%d  %s" % [i + 1, options[i]]
	var row := _hud.get_node("%TypeRow") as Control
	row.visible = mode == "typed"
	var line := _hud.get_node("%Answer") as LineEdit
	line.text = ""
	if row.visible:
		line.grab_focus()
	else:
		line.release_focus()
	(_hud.get_node("%Ring") as Control).visible = mode != ""
	(_hud.get_node("%PromptRow") as Control).modulate.a = 1.0 if mode != "" else 0.0


func _mark_cards(answer: int, chosen: Variant) -> void:
	var cards := _cards()
	(cards.get_child(answer) as Control).modulate = RIGHT_TINT
	if chosen != null and int(chosen) != answer:
		(cards.get_child(int(chosen)) as Control).modulate = WRONG_TINT


func _set_prompt(text: String) -> void:
	(_hud.get_node("%Prompt") as Label).text = text
	(_hud.get_node("%PromptRow") as Control).modulate.a = 1.0


func _update_bars() -> void:
	(_hud.get_node("%BossHp") as ProgressBar).value = _boss_hp
	(_hud.get_node("%FortressHp") as ProgressBar).value = _fortress_hp


func _chest() -> Vector3:
	var bone := _skeleton.find_bone("chest")
	if bone < 0:
		return _model.global_position + Vector3.UP * LOOK_HEIGHT
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


func _dodge() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_camera, "position", DODGE, DODGE_TIME)
	tw.parallel().tween_property(_camera, "rotation:z", -DODGE_ROLL, DODGE_TIME)
	tw.tween_interval(0.25)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_camera, "position", Vector3.ZERO, RETURN_TIME)
	tw.parallel().tween_property(_camera, "rotation:z", 0.0, RETURN_TIME)


func _shake() -> void:
	var tw := create_tween()
	for i in 8:
		var k := SHAKE * (1.0 - i / 8.0)
		tw.tween_property(_camera, "h_offset", randf_range(-k, k), 0.04)
		tw.parallel().tween_property(_camera, "v_offset", randf_range(-k, k), 0.04)
	tw.tween_property(_camera, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(_camera, "v_offset", 0.0, 0.05)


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


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _moment(moment: String) -> void:
	if on_moment.is_valid():
		await on_moment.call(moment)
