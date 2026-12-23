class_name PlayerVisual
extends Node3D
## The body, seen in third person, and the hook's rope.
##
## Away from a fight the body turns to where it runs and carries the weapon low. When it shoots or
## aims, the upper body turns to the crosshair while the legs keep running.

const MODEL: String = "base:model/gangster"
const ROPE_RADIUS: float = 0.025

## First person: the rope leaves from the lower right of the view.
const HAND: Vector3 = Vector3(0.35, -0.35, -0.7)

## The palm, from the shoulder joint.
const PALM: Vector3 = Vector3(0.0, -0.48, 0.0)

## Turns a weapon, which points along -Z, to point along the arm.
const GRIP: Basis = Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0))

## After a shot the weapon stays up this long.
const READY_S: float = 1.6
const MAX_TWIST: float = 1.1
const POSE_RATE: float = 14.0
const LEAN_FORWARD: float = 0.02
const LEAN_SIDE: float = 0.022
const MAX_LEAN: float = 0.55

var _figure: PersonVisual
var _ready_left: float = 0.0

@onready var _body: PlayerBody = get_parent()
@onready var _rope: MeshInstance3D = $Rope


func _ready() -> void:
	top_level = true
	_rope.top_level = true
	_figure = PersonVisual.create(Content.create_asset(MODEL))
	add_child(_figure)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_connect_combat.call_deferred()


func _process(delta: float) -> void:
	# After the camera, which is an earlier sibling.
	global_position = _body.get_global_transform_interpolated().origin
	_ready_left -= delta
	_figure.visible = _body.third_person
	if _figure.visible:
		_pose(delta)
	# The dead lie on their back.
	_figure.rotation.x = PI / 2.0 if _body.is_down else 0.0
	_figure.position.y = PlayerBody.RADIUS if _body.is_down else 0.0
	_rope.visible = _body.hook.attached != GrappleHook.Kind.NONE
	if _rope.visible:
		_stretch_rope()


## Where the body holds a weapon.
func grip() -> Transform3D:
	var hand: Transform3D = _figure.joint(&"ArmR").global_transform
	return Transform3D(hand.basis.orthonormalized() * GRIP, hand * PALM)


func _connect_combat() -> void:
	_body.combat.fired.connect(
		func(_weapon: Weapon, _is_alt: bool) -> void:
			_ready_left = READY_S
			_figure.kick(),
	)
	_body.combat.swung.connect(_figure.strike)


func _pose(delta: float) -> void:
	var view_yaw: float = _body.yaw + PlayerInput.pending_look().x
	var is_ready: bool = _ready_left > 0.0 or _body.is_aiming or _body.combat.weapon.charge > 0.0
	is_ready = is_ready and not _body.is_down
	var run: Vector3 = Vector3(_body.velocity.x, 0.0, _body.velocity.z)
	var is_running: bool = run.length() > 1.5 and _body.vehicle == null
	var run_yaw: float = atan2(-run.x, -run.z) if is_running else view_yaw
	if is_ready:
		# The legs turn as far as the hips allow. Backward, they run in reverse.
		var turn: float = wrapf(run_yaw - view_yaw, -PI, PI)
		if absf(turn) > PI * 0.6:
			turn = wrapf(turn + PI, -PI, PI)
		_figure.facing = view_yaw + clampf(turn, -MAX_TWIST, MAX_TWIST)
	elif is_running or _body.is_aiming:
		_figure.facing = run_yaw
	var behind: float = wrapf(view_yaw - _figure.rotation.y, -PI, PI)
	var twist: float = clampf(behind, -MAX_TWIST, MAX_TWIST) if is_ready else 0.0
	var rate: float = 1.0 - exp(-POSE_RATE * delta)
	_figure.twist = lerpf(_figure.twist, twist, rate)
	_figure.aim = lerpf(_figure.aim, float(is_ready), rate)
	_figure.pitch = _body.pitch if is_ready else 0.0
	_figure.velocity = run if _body.grounded else Vector3.ZERO
	var state: PlayerBody.State = _body.state
	var is_sliding: bool = state == PlayerBody.State.SLIDE
	var is_flying: bool = not _body.grounded and _body.vehicle == null and not is_sliding
	_figure.air = lerpf(_figure.air, float(is_flying), rate)
	_figure.slide = lerpf(_figure.slide, float(is_sliding), rate)
	var low: float = PlayerBody.STAND_HEIGHT - PlayerBody.EYE_BELOW_TOP - _body.eye_height()
	_figure.crouch = 0.0 if is_sliding else clampf(low / PersonVisual.CROUCH_DROP, 0.0, 1.0)
	var is_hooked: bool = _body.hook.attached != GrappleHook.Kind.NONE
	_figure.reach = _body.hook.anchor() if is_hooked else Vector3.INF
	var local: Vector3 = run.rotated(Vector3.UP, -_figure.rotation.y)
	var lean: Vector2 = Vector2(local.z * LEAN_FORWARD, -local.x * LEAN_SIDE)
	# A leaning body would pull the weapon off its target.
	lean *= lerpf(1.0, 0.3, _figure.aim)
	if state == PlayerBody.State.DASH:
		lean *= 1.6
	elif is_sliding:
		lean = Vector2.ZERO
	_figure.lean = _figure.lean.lerp(lean.limit_length(MAX_LEAN), rate)
	_figure.animate(delta)


func _stretch_rope() -> void:
	var from: Vector3 = _body.camera.global_transform * HAND
	if _body.third_person:
		from = _figure.joint(&"ArmL").global_transform * PALM
	var to: Vector3 = _body.hook.anchor()
	var along: Vector3 = to - from
	if along.length() < 0.05:
		_rope.hide()
		return
	var up: Vector3 = along.normalized()
	var side: Vector3 = up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	_rope.global_transform = Transform3D(
		Basis(side * ROPE_RADIUS, along, side.cross(up) * ROPE_RADIUS),
		(from + to) / 2.0,
	)
