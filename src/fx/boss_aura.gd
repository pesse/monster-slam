class_name BossAura
extends Node3D
## Das Zeichen des Mini-Bosses (ADR 0034): ein glühender Kreis am Boden mit aufsteigender
## Glut. Kündigt ihn am Spawnpunkt an und läuft dann unter ihm mit.

const MARK_SHADER := preload("res://assets/shaders/ground_mark.gdshader")
const SPARK_SHADER := preload("res://assets/shaders/spark.gdshader")

## Dunkler Grund, damit der Kreis auf jedem Boden steht; Ringe karminrot, Glut golden.
const COLOR := Color(0.12, 0.03, 0.08, 0.9)
const GLOW := Color(1.0, 0.18, 0.3)
const EMBER := Color(1.0, 0.75, 0.3)
## Kantenlänge des Kreises (m), breiter als der Schlamm eines Zaubers (SlowAura.SIZE).
const SIZE := 8.0
## So lange (s) wächst der Kreis auf.
const GROW_TIME := 0.8


func _ready() -> void:
	var mark := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * SIZE
	quad.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = MARK_SHADER
	mat.set_shader_parameter("color", COLOR)
	mat.set_shader_parameter("glow_color", Vector3(GLOW.r, GLOW.g, GLOW.b))
	mat.set_shader_parameter("ripples", 1.0)
	mat.set_shader_parameter("ring_energy", 4.0)
	mat.set_shader_parameter("glow", 3.0)
	mat.set_shader_parameter("seed", randf())
	mark.mesh = quad
	mark.material_override = mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.position.y = 0.06
	add_child(mark)
	add_child(_embers())
	scale = Vector3(0.1, 1.0, 0.1)
	create_tween().tween_property(self, "scale", Vector3.ONE, GROW_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Glut, die aus dem Kreis steigt.
func _embers() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 24
	p.lifetime = 1.4
	p.position.y = 0.1
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = SIZE * 0.4
	p.emission_ring_inner_radius = SIZE * 0.2
	p.emission_ring_height = 0.0
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.4
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.22
	var quad := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = SPARK_SHADER
	mat.set_shader_parameter("tint", Vector3(EMBER.r, EMBER.g, EMBER.b))
	mat.set_shader_parameter("stretch", 2.5)
	mat.set_shader_parameter("energy", 2.5)
	quad.material = mat
	p.mesh = quad
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, 1))
	p.color_ramp = ramp
	return p
