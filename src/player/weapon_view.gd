class_name WeaponView
extends Node3D
## Draws the held weapon in both views: recoil, reload, switching and melee. It only reads
## [PlayerCombat], and never turns the camera, so the crosshair stays true.

const HIP: Vector3 = Vector3(0.26, -0.24, -0.55)

## Models have their real size, which fills too much of a wide first-person view.
const VIEW_SCALE: float = 0.62
const SHOULDER: Vector3 = Vector3(0.42, 1.25, -0.35)
const RECOIL_RATE: float = 13.0
const SWING_RATE: float = 7.0
const FLASH_S: float = 0.045
const FLASH_COLOR: Color = Color(1.0, 0.85, 0.45)
const SWAY: float = 0.006

var _models: Dictionary[String, Node3D] = { }
var _model: Node3D = null
var _flash: MeshInstance3D
var _flash_left: float = 0.0
var _recoil: float = 0.0
var _swing: float = 0.0
var _raise: float = 0.0
var _time: float = 0.0

@onready var _body: PlayerBody = get_parent()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_flash = MeshInstance3D.new()
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.11
	mesh.height = 0.22
	mesh.radial_segments = 6
	mesh.rings = 2
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = FLASH_COLOR
	mesh.material = material
	_flash.mesh = mesh
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.hide()
	add_child(_flash)
	_connect_combat.call_deferred()


func _process(delta: float) -> void:
	if _model == null:
		return
	var combat: PlayerCombat = _body.combat
	_time += delta
	_recoil *= exp(-RECOIL_RATE * delta)
	_swing = maxf(_swing - SWING_RATE * delta, 0.0)
	_raise *= exp(-18.0 * delta)
	_flash_left -= delta
	_flash.visible = _flash_left > 0.0
	visible = not combat.health.is_dead()
	var frame: Transform3D = _body.camera.global_transform
	var place: Vector3 = HIP
	if _body.third_person:
		var at: Vector3 = _body.get_global_transform_interpolated().origin
		var low: float = _body.eye_height() + PlayerBody.EYE_BELOW_TOP - PlayerBody.STAND_HEIGHT
		frame = Transform3D(_body.view_basis(), at + Vector3.UP * low)
		place = SHOULDER.rotated(Vector3.UP, _body.yaw)
		frame.origin += place
		place = Vector3.ZERO
	else:
		var stride: float = clampf(_body.horizontal_speed() / 11.0, 0.0, 1.0)
		stride *= float(_body.grounded)
		place += Vector3(sin(_time * 7.0), absf(cos(_time * 7.0)), 0.0) * SWAY * stride
	var progress: float = combat.reload_progress()
	var dip: float = sin(clampf(progress, 0.0, 1.0) * PI)
	var shake: float = combat.weapon.charge * 0.004 * sin(_time * 90.0)
	place += Vector3(shake, -0.1 * dip - 0.3 * _raise, 0.13 * _recoil)
	# The swing sweeps the weapon across the view.
	var sweep: float = sin(_swing * PI)
	place += Vector3(-0.3, 0.08, -0.25) * sweep
	var turn: Vector3 = Vector3(0.45 * _recoil - 0.7 * dip - _raise, 0.9 * sweep, 0.6 * dip + sweep)
	var size: float = 1.0 if _body.third_person else VIEW_SCALE
	var pose: Basis = Basis.from_euler(turn) * Basis.from_scale(Vector3.ONE * size)
	global_transform = frame * Transform3D(pose, place)


## The muzzle of the drawn weapon, where tracers start.
func muzzle() -> Vector3:
	if _model == null:
		return _body.eye()
	return (_model.get_node("Muzzle") as Node3D).global_position


func _connect_combat() -> void:
	for weapon: Weapon in _body.combat.weapons:
		var model: Node3D = Content.create_asset(weapon.asset)
		for part: Node in model.find_children("*", "GeometryInstance3D", true, false):
			(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.hide()
		add_child(model)
		_models[weapon.id] = model
	_body.combat.switched.connect(_show_weapon)
	_body.combat.fired.connect(_on_fired)
	_body.combat.swung.connect(
		func() -> void:
			_swing = 1.0,
	)
	_show_weapon(_body.combat.weapon)


func _show_weapon(weapon: Weapon) -> void:
	for id: String in _models:
		_models[id].visible = id == weapon.id
	_model = _models[weapon.id]
	_raise = 1.0
	_recoil = 0.0


func _on_fired(weapon: Weapon, is_alt: bool) -> void:
	_recoil = weapon.stat("alt_recoil" if is_alt else "recoil")
	_body.camera.shake(_recoil * 0.35)
	_flash.position = (_model.get_node("Muzzle") as Node3D).position
	_flash.scale = Vector3.ONE * (0.6 + _recoil * 0.7)
	_flash_left = FLASH_S if Settings.flag("flashing_effects") else 0.0
