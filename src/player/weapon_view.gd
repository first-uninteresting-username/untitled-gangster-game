class_name WeaponView
extends Node3D
## Draws the held weapon in both views: recoil, pumping, reloading, shells, switching and melee. It
## only reads [PlayerCombat], and never turns the view, so the crosshair stays true.

const HIP: Vector3 = Vector3(0.22, -0.2, -0.46)
## Taking aim: the sights just below the crosshair.
const SIGHTS: Vector3 = Vector3(0.0, -0.155, -0.4)

## In third person, weapons are a little too big, to be seen at all.
const BODY_SCALE: float = 1.3
const SHELL_BURSTS: int = 8

## Models have their real size, which fills too much of a wide first-person view.
const VIEW_SCALE: float = 0.72

## Recoil is a spring that every shot kicks.
const SPRING: float = 230.0
const DAMPING: float = 19.0
const KICK: float = 17.0
const SWING_RATE: float = 6.0
const SWAY: float = 0.011
const TURN_SWAY: float = 0.5
const PUMP_DELAY_S: float = 0.16
const PUMP_S: float = 0.3
const PUMP_TRAVEL: float = 0.13
const CHAMBERS: int = 6


## One weapon model and the parts that move.
class Model:
	extends RefCounted

	var root: Node3D
	var muzzle: Node3D
	var eject: Node3D
	var cylinder: Node3D
	var hammer: Node3D
	var pump: Node3D
	var arms: Array[Node3D] = []
	var pump_rest: Vector3 = Vector3.ZERO


var _models: Dictionary[String, Model] = { }
var _model: Model = null
var _flash: MuzzleFlash = MuzzleFlash.new()
var _shells: Array[CPUParticles3D] = []
var _next_shell: int = 0
var _glow: MeshInstance3D = MeshInstance3D.new()
var _recoil: float = 0.0
var _recoil_speed: float = 0.0
var _roll: float = 0.0
var _swing: float = 0.0
var _raise: float = 0.0
var _time: float = 0.0

# Time since the shot, for the pump, and how far the cylinder has to turn.
var _since_shot: float = 10.0
var _has_ejected: bool = true
var _cylinder_angle: float = 0.0
var _cylinder_target: float = 0.0
var _last_look: Vector2 = Vector2.ZERO
var _lag: Vector2 = Vector2.ZERO

@onready var _body: PlayerBody = get_parent()
@onready var _visual: PlayerVisual = $"../Visual"


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_flash)
	for i: int in SHELL_BURSTS:
		_shells.append(_build_shells())
	_build_glow()
	_connect_combat.call_deferred()


func _process(delta: float) -> void:
	if _model == null:
		return
	var combat: PlayerCombat = _body.combat
	_time += delta
	_swing = maxf(_swing - SWING_RATE * delta, 0.0)
	_raise *= exp(-16.0 * delta)
	_spring(minf(delta, 0.033))
	visible = not combat.health.is_dead()
	_move_parts(combat, delta)
	_place(combat, delta)


## The muzzle of the drawn weapon, where tracers start.
func muzzle() -> Vector3:
	return _body.eye() if _model == null else _model.muzzle.global_position


func _spring(delta: float) -> void:
	_recoil_speed += (-SPRING * _recoil - DAMPING * _recoil_speed) * delta
	_recoil += _recoil_speed * delta


func _place(combat: PlayerCombat, delta: float) -> void:
	# The body has its own.
	for arm: Node3D in _model.arms:
		arm.visible = not _body.third_person
	var frame: Transform3D = _body.camera.global_transform
	var place: Vector3 = Vector3.ZERO
	var turn: Vector3 = Vector3.ZERO
	if _body.third_person:
		# The arm does the moving.
		frame = _visual.grip()
	else:
		var sighted: float = smoothstep(0.0, 1.0, _body.aim_share)
		place = HIP.lerp(SIGHTS, sighted)
		var stride: float = clampf(_body.horizontal_speed() / 11.0, 0.0, 1.0)
		stride *= float(_body.grounded) * (1.0 - 0.8 * sighted)
		place += Vector3(sin(_time * 8.0), -absf(cos(_time * 8.0)), 0.0) * SWAY * stride
		# The weapon follows the view a little late.
		var look: Vector2 = Vector2(_body.yaw, _body.pitch)
		var moved: Vector2 = Vector2(wrapf(look.x - _last_look.x, -PI, PI), look.y - _last_look.y)
		_last_look = look
		_lag = ((_lag + moved) * exp(-14.0 * delta)).limit_length(0.25)
		turn += Vector3(-_lag.y, -_lag.x, _lag.x) * TURN_SWAY
		place.y -= clampf(_body.velocity.y * 0.0018, -0.05, 0.05)
	var reload: float = sin(clampf(combat.reload_progress(), 0.0, 1.0) * PI)
	var charge: float = combat.weapon.charge
	var shake: Vector3 = Vector3(sin(_time * 90.0), cos(_time * 77.0), 0.0) * charge * 0.005
	place += shake + Vector3(-0.05, 0.03, 0.05) * charge
	place += Vector3(0.0, -0.07 * reload - 0.35 * _raise, 0.2 * _recoil)
	var sweep: float = sin(_swing * PI)
	if not _body.third_person:
		place += Vector3(-0.34, 0.1, -0.3) * sweep
	else:
		sweep = 0.0
	turn += Vector3(0.75 * _recoil - 0.9 * _raise, 1.0 * sweep, _roll * _recoil + 1.1 * sweep)
	turn += Vector3(0.35, 0.25, 0.75) * reload
	var size: float = BODY_SCALE if _body.third_person else VIEW_SCALE
	var pose: Basis = Basis.from_euler(turn) * Basis.from_scale(Vector3.ONE * size)
	global_transform = frame * Transform3D(pose, place)
	_flash.global_transform = Transform3D(global_basis.orthonormalized(), muzzle())
	_glow.global_position = muzzle()
	_glow.visible = charge > 0.0
	_glow.scale = Vector3.ONE * (0.2 + charge) * (
		1.25 if charge >= 1.0 and int(_time * 24.0) % 2 else 1.0
	)


func _move_parts(combat: PlayerCombat, delta: float) -> void:
	_since_shot += delta
	if _model.cylinder != null:
		if combat.weapon.is_reloading():
			_cylinder_target += delta * 24.0
		_cylinder_angle = lerpf(_cylinder_angle, _cylinder_target, 1.0 - exp(-22.0 * delta))
		_model.cylinder.rotation.z = _cylinder_angle
		_model.hammer.rotation.x = 0.7 * maxf(combat.weapon.charge, clampf(_recoil * 2.0, 0.0, 1.0))
	if _model.pump != null:
		var way: float = clampf((_since_shot - PUMP_DELAY_S) / PUMP_S, 0.0, 1.0)
		if combat.weapon.is_reloading():
			way = fposmod(combat.reload_progress() * 3.0, 1.0)
		_model.pump.position = _model.pump_rest + Vector3.BACK * PUMP_TRAVEL * sin(way * PI)
		if not _has_ejected and way > 0.35:
			_has_ejected = true
			_eject(1)
			Events.sound_made.emit(&"pump", _body.chest())


func _connect_combat() -> void:
	for weapon: Weapon in _body.combat.weapons:
		var model: Model = Model.new()
		model.root = Content.create_asset(weapon.asset)
		for part: Node in model.root.find_children("*", "GeometryInstance3D", true, false):
			(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.muzzle = _part(model.root, "Muzzle")
		model.eject = _part(model.root, "Eject")
		model.cylinder = _part(model.root, "Cylinder")
		model.hammer = _part(model.root, "Hammer")
		model.pump = _part(model.root, "Pump")
		for arm: String in ["ArmL", "ArmR"]:
			if _part(model.root, arm) != null:
				model.arms.append(_part(model.root, arm))
		if model.pump != null:
			model.pump_rest = model.pump.position
		model.root.hide()
		add_child(model.root)
		_models[weapon.id] = model
	_body.combat.switched.connect(_show_weapon)
	_body.combat.fired.connect(_on_fired)
	_body.combat.swung.connect(
		func() -> void:
			_swing = 1.0,
	)
	_body.combat.reload_pressed.connect(_on_reload_pressed)
	_show_weapon(_body.combat.weapon)


func _show_weapon(weapon: Weapon) -> void:
	for id: String in _models:
		_models[id].root.visible = id == weapon.id
	_model = _models[weapon.id]
	_raise = 1.0
	_recoil = 0.0
	_recoil_speed = 0.0
	_has_ejected = true


func _on_fired(weapon: Weapon, is_alt: bool) -> void:
	var strength: float = weapon.stat("alt_recoil" if is_alt else "recoil")
	_recoil_speed += KICK * strength
	_roll = randf_range(-0.5, 0.5)
	_since_shot = 0.0
	_has_ejected = _model.pump == null
	if _model.pump == null and _model.cylinder == null:
		_eject(1)
	_cylinder_target += TAU / CHAMBERS
	_body.camera.shake(0.12 + strength * 0.3)
	# Close to the eye, a full flash would hide the target.
	_flash.fire((0.65 + strength * 0.55) * lerpf(1.0, 0.5, _body.aim_share))


## A revolver throws out all its shells at once.
func _on_reload_pressed(result: Weapon.ReloadPress) -> void:
	if result == Weapon.ReloadPress.STARTED and _model.cylinder != null:
		_eject(CHAMBERS)
	elif result == Weapon.ReloadPress.PERFECT:
		_recoil_speed += KICK * 0.4


func _eject(count: int) -> void:
	var shells: CPUParticles3D = _shells[_next_shell]
	_next_shell = (_next_shell + 1) % SHELL_BURSTS
	shells.amount = count
	shells.global_position = _model.eject.global_position
	shells.direction = global_basis.x + Vector3.UP
	# Next to the eye they would look like barrels.
	shells.scale_amount_min = lerpf(1.0, 0.45, _body.aim_share)
	shells.scale_amount_max = shells.scale_amount_min
	shells.restart()


func _build_shells() -> CPUParticles3D:
	var shells: CPUParticles3D = CPUParticles3D.new()
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.012
	mesh.bottom_radius = 0.012
	mesh.height = 0.05
	mesh.radial_segments = 6
	mesh.rings = 0
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.65, 0.15)
	mesh.material = material
	shells.mesh = mesh
	shells.emitting = false
	shells.one_shot = true
	shells.explosiveness = 1.0
	shells.lifetime = 0.8
	shells.direction = Vector3(1.0, 1.1, 0.2)
	shells.spread = 14.0
	shells.gravity = Vector3.DOWN * 12.0
	shells.initial_velocity_min = 2.2
	shells.initial_velocity_max = 3.4
	shells.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shells)
	return shells


func _build_glow() -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.055
	mesh.height = 0.11
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = CombatEffects.glow(Color(1.0, 0.45, 0.1))
	_glow.mesh = mesh
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.hide()
	add_child(_glow)


static func _part(model: Node3D, part_name: String) -> Node3D:
	return model.find_child(part_name, true, false) as Node3D
