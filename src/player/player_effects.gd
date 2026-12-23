class_name PlayerEffects
extends Node3D
## Particles at the player's feet: sparks while sliding, and dust on landing.

const SPARK_COLOR: Color = Color(1.0, 0.75, 0.3)
const DUST_COLOR: Color = Color(0.85, 0.8, 0.74, 0.7)
const DUST_MIN_IMPACT: float = 9.0
const SPARK_MIN_SPEED: float = 8.0

var _sparks: CPUParticles3D
var _dust: CPUParticles3D

@onready var _body: PlayerBody = get_parent()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sparks = _make(28, 0.35, 0.035, SPARK_COLOR)
	_sparks.spread = 28.0
	_sparks.gravity = Vector3.DOWN * 14.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 8.0
	_dust = _make(22, 0.45, 0.16, DUST_COLOR)
	_dust.one_shot = true
	_dust.explosiveness = 1.0
	_dust.direction = Vector3.UP
	_dust.spread = 80.0
	_dust.gravity = Vector3.DOWN * 3.0
	_body.landed.connect(_on_landed)


func _process(_delta: float) -> void:
	global_position = _body.get_global_transform_interpolated().origin + Vector3.UP * 0.05
	var is_sliding: bool = _body.state == PlayerBody.State.SLIDE
	var speed: float = _body.velocity.length()
	_sparks.emitting = is_sliding and speed > SPARK_MIN_SPEED and _amount() > 0.0
	if _sparks.emitting:
		# Thrown back and up, relative to the ground.
		_sparks.direction = (-_body.velocity / speed + Vector3.UP * 0.6).normalized()


func _on_landed(impact: float) -> void:
	if impact < DUST_MIN_IMPACT or _amount() <= 0.0:
		return
	var force: float = clampf(impact / 45.0, 0.2, 1.0)
	_dust.initial_velocity_min = 2.0 + force * 4.0
	_dust.initial_velocity_max = 4.0 + force * 8.0
	_dust.restart()


static func _amount() -> float:
	return Settings.number("speed_effects")


func _make(count: int, seconds: float, size: float, color: Color) -> CPUParticles3D:
	var particles: CPUParticles3D = CPUParticles3D.new()
	particles.emitting = false
	particles.amount = count
	particles.lifetime = seconds
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.25
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = shrink
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	particles.mesh = mesh
	add_child(particles)
	return particles
