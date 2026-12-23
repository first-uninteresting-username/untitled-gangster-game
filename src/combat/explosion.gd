class_name Explosion
extends Node3D
## Draws one blast: a fireball, a ring that shows its reach, smoke and a light.

const LENGTH_S: float = 0.42
const FIRE_COLORS: Array[Color] = [
	Color(1.0, 0.98, 0.8),
	Color(1.0, 0.7, 0.15),
	Color(0.95, 0.25, 0.05),
]

var _time: float = LENGTH_S
var _radius: float = 1.0
var _balls: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _light: OmniLight3D = OmniLight3D.new()
var _smoke: CPUParticles3D = CPUParticles3D.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for color: Color in FIRE_COLORS:
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.radial_segments = 9
		ball.rings = 5
		var material: StandardMaterial3D = CombatEffects.glow(color)
		# The shells add up, so the middle is the brightest.
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color.a = 0.75
		ball.material = material
		_balls.append(_drawn(ball))
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 4
	torus.material = CombatEffects.glow(FIRE_COLORS[1])
	_ring = _drawn(torus)
	_light.light_color = FIRE_COLORS[1]
	_light.hide()
	add_child(_light)
	_build_smoke()


func go(at: Vector3, radius: float) -> void:
	global_position = at
	_radius = radius
	_time = 0.0
	_light.omni_range = radius * 2.5
	_light.visible = Settings.flag("flashing_effects")
	_smoke.scale_amount_min = radius * 0.12
	_smoke.scale_amount_max = radius * 0.3
	_smoke.initial_velocity_max = radius * 1.8
	_smoke.restart()
	_draw()


func _process(delta: float) -> void:
	if _time >= LENGTH_S:
		return
	_time += delta
	_draw()


func _draw() -> void:
	var way: float = clampf(_time / LENGTH_S, 0.0, 1.0)
	var is_over: bool = way >= 1.0
	for i: int in _balls.size():
		# The bright core dies first, the red shell last.
		var life: float = clampf(way / (0.4 + 0.3 * i), 0.0, 1.0)
		var grown: float = sin(sqrt(life) * PI) * (0.26 + 0.14 * i)
		_balls[i].visible = not is_over and grown > 0.01
		_balls[i].scale = Vector3.ONE * maxf(grown * _radius, 0.001)
		_balls[i].rotation = Vector3(i, way * 2.0, i * 2.0)
	var reach: float = maxf(_radius * (1.0 - pow(1.0 - way, 3.0)), 0.01)
	_ring.visible = not is_over
	_ring.scale = Vector3(reach, reach * 0.35, reach)
	_ring.transparency = way
	_light.light_energy = 9.0 * (1.0 - way)
	if is_over:
		_light.hide()


func _drawn(mesh: Mesh) -> MeshInstance3D:
	var drawn: MeshInstance3D = MeshInstance3D.new()
	drawn.mesh = mesh
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.hide()
	add_child(drawn)
	return drawn


func _build_smoke() -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 7
	mesh.rings = 4
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.19, 0.22)
	material.roughness = 1.0
	mesh.material = material
	_smoke.mesh = mesh
	_smoke.emitting = false
	_smoke.one_shot = true
	_smoke.explosiveness = 0.95
	_smoke.amount = 14
	_smoke.lifetime = 1.1
	_smoke.direction = Vector3.UP
	_smoke.spread = 80.0
	_smoke.gravity = Vector3.UP * 2.0
	_smoke.damping_min = 6.0
	_smoke.damping_max = 9.0
	_smoke.initial_velocity_min = 2.0
	_smoke.scale_amount_curve = CombatEffects.shrinking()
	add_child(_smoke)
