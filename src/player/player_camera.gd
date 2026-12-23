class_name PlayerCamera
extends Camera3D
## Draws the player's view in first or third person.
##
## It only reads [PlayerBody]. It runs once per drawn frame, in real time, and adds mouse movement
## that the simulation has not seen yet, so aiming has no tick of delay. Effects roll and move the
## camera but never turn it, so the crosshair always shows the true aim.

## Per second: how fast each value closes in on its target.
const HEIGHT_RATE: float = 24.0
const TILT_RATE: float = 14.0
const FOV_RATE: float = 10.0
const BOOM_RATE: float = 10.0
const SHAKE_DECAY: float = 4.5
const DIP_RATE: float = 11.0

const SLIDE_TILT: float = deg_to_rad(5.0)
const STRAFE_TILT: float = deg_to_rad(1.6)
const SPEED_FOV: float = 16.0
const SLIDE_FOV: float = 6.0
const DASH_FOV: float = 10.0

## Third person shows more of the street anyway, and a wide view shrinks the body.
const THIRD_PERSON_FOV: float = -14.0
const FOV_MAX: float = 150.0
const FULL_FOV_SPEED: float = 45.0
const SHAKE_METERS: float = 0.12
const SHAKE_SPEED: float = 38.0

var _height: float = 1.6
var _tilt: float = 0.0
var _fov_kick: float = 0.0
var _boom: float = 0.0
var _step: float = 0.0
var _dip: float = 0.0
var _shake: float = 0.0
var _time: float = 0.0
var _noise: FastNoiseLite = FastNoiseLite.new()

@onready var _body: PlayerBody = get_parent()


func _ready() -> void:
	# Placed by hand from the interpolated body, once per frame.
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Vertical FOV keeps its meaning on every aspect ratio; the option is horizontal at 16:9.
	keep_aspect = Camera3D.KEEP_HEIGHT
	_noise.frequency = 1.0
	_body.stepped.connect(
		func(height: float) -> void:
			_step += height,
	)
	_body.landed.connect(
		func(impact: float) -> void:
			_dip = maxf(_dip, clampf(impact * 0.009, 0.0, 0.35)),
	)
	_body.slammed.connect(
		func(_at: Vector3, fall: float) -> void:
			shake(clampf(0.4 + fall * 0.04, 0.0, 1.5)),
	)
	_place(0.0)


func _process(delta: float) -> void:
	_place(delta / Engine.time_scale)


## Adds screen shake. 1 is a strong hit.
func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


func _place(delta: float) -> void:
	_time += delta
	var look: Vector2 = Vector2(_body.yaw, _body.pitch) + PlayerInput.pending_look()
	look.y = clampf(look.y, -PlayerBody.MAX_PITCH, PlayerBody.MAX_PITCH)
	var view: Basis = Basis.from_euler(Vector3(look.y, look.x, 0.0))
	_height = lerpf(_height, _body.eye_height(), _blend(HEIGHT_RATE, delta))
	_step *= 1.0 - _blend(HEIGHT_RATE, delta)
	_dip *= 1.0 - _blend(DIP_RATE, delta)
	var at: Vector3 = _body.get_global_transform_interpolated().origin
	var eye: Vector3 = at + Vector3.UP * (_height - _step - _dip)
	if _body.third_person:
		eye = _pull_back(eye, view, delta)
	else:
		_boom = 0.0
	global_transform = Transform3D(
		view * Basis(Vector3.BACK, _roll(view, delta)),
		eye + view * _shake_offset(delta),
	)
	_update_fov(delta)


func _pull_back(eye: Vector3, view: Basis, delta: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var offset: Vector3 = _body.boom_offset()
	var place: Vector3 = CameraBoom.place(space, eye, view, offset, _body.ignored_bodies())
	var free: float = eye.distance_to(place)
	# In front of an obstacle at once, back out smoothly.
	_boom = free if _boom <= 0.0 else minf(free, lerpf(_boom, free, _blend(BOOM_RATE, delta)))
	return eye + view * offset.normalized() * _boom


func _roll(view: Basis, delta: float) -> float:
	var target: float = 0.0
	if _body.state == PlayerBody.State.SLIDE:
		target = SLIDE_TILT
	elif _body.state != PlayerBody.State.VEHICLE:
		var side: float = _body.velocity.dot(view.x) / _body.values.run_speed
		target = -clampf(side, -2.0, 2.0) * STRAFE_TILT
	_tilt = lerpf(_tilt, target, _blend(TILT_RATE, delta))
	return _tilt * Settings.number("camera_tilt")


func _shake_offset(delta: float) -> Vector3:
	_shake = maxf(_shake - SHAKE_DECAY * delta * maxf(_shake, 0.2), 0.0)
	var size: float = _shake * SHAKE_METERS * Settings.number("screen_shake")
	var at: float = _time * SHAKE_SPEED
	return Vector3(_noise.get_noise_1d(at), _noise.get_noise_1d(at + 500.0), 0.0) * size * 2.0


func _update_fov(delta: float) -> void:
	var fast: float = inverse_lerp(_body.values.run_speed, FULL_FOV_SPEED, _body.velocity.length())
	var target: float = clampf(fast, 0.0, 1.0) * SPEED_FOV
	if _body.state == PlayerBody.State.SLIDE:
		target += SLIDE_FOV
	elif _body.state == PlayerBody.State.DASH:
		target += DASH_FOV
	if _body.third_person:
		target += THIRD_PERSON_FOV
	_fov_kick = lerpf(_fov_kick, target, _blend(FOV_RATE, delta))
	var wide: float = minf(Settings.number("fov") + _fov_kick, FOV_MAX)
	var zoom: float = lerpf(1.0, _body.values.aim_zoom, smoothstep(0.0, 1.0, _body.aim_share))
	var horizontal: float = deg_to_rad(wide * zoom)
	fov = rad_to_deg(2.0 * atan(tan(horizontal / 2.0) * 9.0 / 16.0))


static func _blend(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)
