class_name MuzzleFlash
extends Node3D
## A spiky flash, a short light and a puff of smoke. It points along -Z.

const FLASH_S: float = 0.055
const SPIKES: int = 6
const COLOR: Color = Color(1.0, 0.78, 0.28)
const CORE_COLOR: Color = Color(1.0, 0.97, 0.8)
const LIGHT_ENERGY: float = 5.0

var _spikes: Node3D = Node3D.new()
var _light: OmniLight3D = OmniLight3D.new()
var _smoke: CPUParticles3D = CPUParticles3D.new()
var _left: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_spikes)
	_add_spike(Vector3.FORWARD, 0.62, 0.1, CORE_COLOR)
	for i: int in SPIKES:
		var angle: float = TAU * i / SPIKES
		var out: Vector3 = Vector3(cos(angle), sin(angle), -0.8).normalized()
		_add_spike(out, 0.34 if i % 2 == 0 else 0.22, 0.055, COLOR)
	_spikes.hide()
	_light.light_color = COLOR
	_light.omni_range = 9.0
	_light.hide()
	add_child(_light)
	_build_smoke()


func fire(size: float) -> void:
	_smoke.scale_amount_min = 0.5 * size
	_smoke.scale_amount_max = 1.2 * size
	_smoke.restart()
	if not Settings.flag("flashing_effects"):
		return
	_left = FLASH_S
	_spikes.scale = Vector3.ONE * size
	_spikes.rotation.z = randf() * TAU
	_light.light_energy = LIGHT_ENERGY * size
	_spikes.show()
	_light.show()


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	_light.light_energy *= exp(-20.0 * delta)
	if _left <= 0.0:
		_spikes.hide()
		_light.hide()


func _add_spike(out: Vector3, length: float, radius: float, color: Color) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 4
	mesh.rings = 0
	mesh.material = CombatEffects.glow(color)
	var spike: MeshInstance3D = MeshInstance3D.new()
	spike.mesh = mesh
	spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spike.quaternion = Quaternion(Vector3.UP, out)
	spike.position = out * length / 2.0
	_spikes.add_child(spike)


func _build_smoke() -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.14
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = CombatEffects.glow(Color(0.75, 0.75, 0.8))
	_smoke.mesh = mesh
	_smoke.emitting = false
	_smoke.one_shot = true
	_smoke.explosiveness = 1.0
	_smoke.amount = 7
	_smoke.lifetime = 0.4
	_smoke.direction = Vector3.FORWARD
	_smoke.spread = 16.0
	_smoke.gravity = Vector3.UP * 1.5
	_smoke.initial_velocity_min = 1.0
	_smoke.initial_velocity_max = 4.5
	_smoke.scale_amount_curve = CombatEffects.shrinking()
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)
