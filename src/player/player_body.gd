class_name PlayerBody
extends CharacterBody3D
## The player's movement simulation (SPEC.md section 3).
##
## [method simulate] advances one tick from an [InputFrame] and nothing else, so tests can run it
## in a plain loop. Everything the player sees or hears of it lives in [PlayerCamera],
## [PlayerFeedback] and [PlayerVisual], which only read this class.
##
## The origin is at the feet. Momentum is never silently deleted: a state change keeps velocity,
## and only the losses written here apply.

signal jumped
signal wall_jumped
signal dashed
signal slide_started
## The player jumped off a slam. [param height] is how far up it goes.
signal bounced(height: float)
signal slammed(at: Vector3, fall: float)
signal landed(impact: float)
signal hook_attached(kind: GrappleHook.Kind)
signal hook_released
## The player ran a light object over at [param speed].
signal knocked(body: RigidBody3D, speed: float)

## The body moved up a small step at once. The camera smooths it.
signal stepped(height: float)

enum State {
	GROUND,
	AIR,
	SLIDE,
	CROUCH,
	DASH,
	SLAM,
	HOOK,
	MANTLE,
	VEHICLE,
}

const GROUP: StringName = &"player"
const MAX_PITCH: float = deg_to_rad(89.0)
const FLY_ACCELERATION: float = 12.0

const RADIUS: float = 0.4
const STAND_HEIGHT: float = 1.8
const LOW_HEIGHT: float = 1.0
const EYE_BELOW_TOP: float = 0.2
const CHEST_SHARE: float = 0.65

const MARGIN: float = 0.001
const MAX_BOUNCES: int = 5
const LEDGE_DEPTH: float = 0.35
const SNAP_RETRY_HEIGHT: float = 0.05

## Below this speed there is no direction to preserve.
const TURN_MIN_SPEED: float = 2.0

## How long a touched wall can still be jumped off.
const WALL_MEMORY_S: float = 0.12

const HOOK_SLOW_RADIUS: float = 4.0
const HOOK_ARRIVE_DISTANCE: float = 2.0
const INTERACT_RANGE: float = 5.0
const INTERACT_BUFFER_S: float = 0.25
const VEHICLE_EXIT_HEIGHT: float = 0.6

## How long the player passes through a vehicle just left, or an object just knocked away.
const PASS_THROUGH_S: float = 0.6

## Falling below this returns the player to the last safe ground.
const VOID_HEIGHT: float = -40.0

## The simulation state that a recording needs, besides position, velocity and slow motion.
const STATE_FIELDS: Array[StringName] = [
	&"yaw",
	&"pitch",
	&"third_person",
	&"state",
	&"grounded",
	&"floor_normal",
	&"dash_charge",
	&"wall_jumps_left",
	&"last_safe_position",
	&"_is_low",
	&"_jump_buffer",
	&"_hook_buffer",
	&"_interact_buffer",
	&"_coyote",
	&"_can_cut_jump",
	&"_dash_left",
	&"_dash_direction",
	&"_dash_speed",
	&"_dash_floor",
	&"_dash_rise",
	&"_slide_time",
	&"_since_boost",
	&"_slam_from",
	&"_bounce_left",
	&"_bounce_fall",
	&"_wall_normal",
	&"_wall_speed",
	&"_wall_age",
	&"_mantle_from",
	&"_mantle_to",
	&"_mantle_time",
	&"_mantle_duration",
]

var yaw: float = 0.0
var pitch: float = 0.0
var third_person: bool = false

## Holding the aim button, and how far the view has moved in, from 0 to 1.
var is_aiming: bool = false
var aim_share: float = 0.0

var state: State = State.AIR
var grounded: bool = false
var floor_normal: Vector3 = Vector3.UP

## Whole charges are usable; the fraction is the one refilling.
var dash_charge: float = 0.0
var wall_jumps_left: int = 0
var last_safe_position: Vector3 = Vector3.ZERO

var values: MovementValues = MovementValues.new()
var slow_motion: SlowMotion = SlowMotion.new(values)
var hook: GrappleHook = GrappleHook.new(values)

## While dead. The body still falls and slides, but ignores the buttons.
var is_down: bool = false

## Null on foot.
var vehicle: Vehicle = null

var _input: InputFrame = InputFrame.new()

# The capsule stays low while there is no room to stand, whatever the state.
var _is_low: bool = false

# Input buffers. They run in real time, so slow motion does not stretch them.
var _jump_buffer: float = 0.0
var _hook_buffer: float = 0.0
var _interact_buffer: float = 0.0

var _coyote: float = 0.0
var _can_cut_jump: bool = false

var _dash_left: float = 0.0
var _dash_direction: Vector3 = Vector3.ZERO
var _dash_speed: float = 0.0

# After a dash, speed settles toward this. Zero when there is nothing to settle.
var _dash_floor: float = 0.0
var _dash_rise: float = 0.0

var _slide_time: float = 0.0
var _since_boost: float = 100.0
var _slam_from: float = 0.0

# While this runs, a jump turns the last slam's fall into height.
var _bounce_left: float = 0.0
var _bounce_fall: float = 0.0

var _wall_normal: Vector3 = Vector3.ZERO
var _wall_speed: float = 0.0
var _wall_age: float = 100.0

var _mantle_from: Vector3 = Vector3.ZERO
var _mantle_to: Vector3 = Vector3.ZERO
var _mantle_time: float = 0.0
var _mantle_duration: float = 0.0

# The moving thing underfoot. While on it, `velocity` is relative to it.
var _floor_body: Node3D = null
var _floor_local: Vector3 = Vector3.ZERO
var _floor_velocity: Vector3 = Vector3.ZERO

# Bodies the player passes through, and for how much longer.
var _passing: Dictionary[RID, float] = { }

var _shape: CylinderShape3D

@onready var camera: PlayerCamera = $Camera
@onready var combat: PlayerCombat = $Combat
@onready var _collision: CollisionShape3D = $Shape


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	# A cylinder, unlike a capsule, leaves ledges cleanly instead of rolling over them.
	_shape = CylinderShape3D.new()
	_shape.radius = RADIUS
	_collision.shape = _shape
	_set_low(false)
	dash_charge = values.dash_charges
	wall_jumps_left = int(values.wall_jumps)
	last_safe_position = global_position


func _exit_tree() -> void:
	slow_motion.set_active(false)


func _physics_process(_delta: float) -> void:
	var input: InputFrame = PlayerInput.current
	if is_down:
		input = InputFrame.new()
		input.look = PlayerInput.current.look
	simulate(input, 1.0 / Engine.physics_ticks_per_second)
	PlayerInput.look_scale = lerpf(1.0, values.aim_look, aim_share)
	PlayerInput.is_near_target = hook.target.kind > GrappleHook.Kind.PULL


## Advances one tick. [param real_delta] is unscaled: the engine applies a new time scale only
## from its next frame, which would make replays depend on the frame rate.
func simulate(input: InputFrame, real_delta: float) -> void:
	_input = input
	yaw = wrapf(yaw + input.look.x, -PI, PI)
	pitch = clampf(pitch + input.look.y, -MAX_PITCH, MAX_PITCH)
	if input.is_just_pressed(Controls.GameButton.CAMERA_TOGGLE):
		third_person = not third_person
	is_aiming = input.is_held(Controls.GameButton.AIM)
	aim_share = move_toward(aim_share, float(is_aiming), real_delta / values.aim_time_s)
	slow_motion.tick(input.is_just_pressed(Controls.GameButton.SLOW_MOTION), real_delta)
	var delta: float = real_delta * Engine.time_scale
	_tick_timers(real_delta, delta)
	if Cheats.noclip:
		_fly(delta)
	elif state == State.VEHICLE:
		_ride()
	else:
		_ride_floor()
		_act()
		_advance_all(delta)
		if _floor_body != null:
			_floor_local = _floor_body.global_transform.affine_inverse() * global_position
		if hook.attached != GrappleHook.Kind.NONE and not hook.tick(self, delta):
			_release_hook()
	if grounded and state != State.VEHICLE and _floor_body == null:
		last_safe_position = global_position
	elif global_position.y < VOID_HEIGHT and not Cheats.noclip:
		teleport(last_safe_position)
	hook.aim(self)


## The name of the current movement state, for the debug overlay.
func state_name() -> String:
	return "noclip" if Cheats.noclip else (State.find_key(state) as String).to_lower()


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func view_basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


func eye() -> Vector3:
	return global_position + Vector3.UP * eye_height()


func eye_height() -> float:
	return _height() - EYE_BELOW_TOP


## Where the rope starts.
func chest() -> Vector3:
	return global_position + Vector3.UP * _height() * CHEST_SHARE


## Where the player aims from: the eye, or the camera in third person.
func view_origin() -> Vector3:
	if not third_person:
		return eye()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	return CameraBoom.place(space, eye(), view_basis(), boom_offset(), ignored_bodies())


func boom_offset() -> Vector3:
	if vehicle != null:
		return CameraBoom.VEHICLE_SHOULDER
	return CameraBoom.SHOULDER.lerp(CameraBoom.AIM_SHOULDER, smoothstep(0.0, 1.0, aim_share))


## Bodies that the player's own aim and camera ignore.
func ignored_bodies() -> Array[RID]:
	var rids: Array[RID] = [get_rid()]
	if vehicle != null:
		rids.append(vehicle.get_rid())
	return rids


## Whether the player is dashing. The damage pipeline ignores hits then.
func is_invulnerable() -> bool:
	return state == State.DASH


## The closest vehicle the player can enter, or null.
func vehicle_in_reach() -> Vehicle:
	if vehicle != null:
		return null
	var best: Vehicle = null
	var best_distance: float = INTERACT_RANGE
	for node: Node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var distance: float = (node as Vehicle).seat_position().distance_to(chest())
		if distance < best_distance:
			best = node
			best_distance = distance
	return best


## Moves the body without interpolating from the old position, and stops it.
func teleport(target: Vector3) -> void:
	_leave_vehicle()
	_release_hook()
	_leave_ground()
	state = State.AIR
	_dash_floor = 0.0
	global_position = target
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## Adds to the player's velocity, as a blast does. An upward push also breaks off a slam.
func push(change: Vector3) -> void:
	if state == State.VEHICLE or state == State.MANTLE:
		return
	if state == State.DASH:
		velocity = _dash_exit()
		if grounded:
			velocity = _flat(_dash_direction).normalized() * _dash_speed
		_dash_left = 0.0
		state = State.GROUND if grounded else State.AIR
	if change.y > 0.0 and (grounded or state == State.SLAM):
		_leave_ground()
		_coyote = 0.0
		state = State.AIR
	_dash_floor = 0.0
	_can_cut_jump = false
	velocity += change


## How far the shockwave of a slam from [param fall] meters reaches.
func slam_radius(fall: float) -> float:
	return clampf(fall, values.slam_radius_min, values.slam_radius_max)


func refill() -> void:
	dash_charge = values.dash_charges
	slow_motion.meter = 1.0


## Everything a replay needs to start from the same situation, as plain JSON data. The rope and a
## vehicle are not included, because they belong to other objects.
func get_state() -> Dictionary:
	var data: Dictionary = {
		"position": _to_json(global_position),
		"velocity": _to_json(velocity + _floor_velocity),
		"slow_motion_meter": slow_motion.meter,
		"slow_motion_active": slow_motion.is_active,
	}
	for field: StringName in STATE_FIELDS:
		data[String(field)] = _to_json(get(field))
	if state == State.HOOK or state == State.VEHICLE:
		data["state"] = State.AIR
	return data


func set_state(data: Dictionary) -> void:
	teleport(vector_from(data["position"]))
	velocity = vector_from(data["velocity"])
	slow_motion.meter = data["slow_motion_meter"]
	slow_motion.set_active(data["slow_motion_active"])
	for field: StringName in STATE_FIELDS:
		var value: Variant = data[String(field)]
		set(field, vector_from(value as Array) if value is Array else value)
	_set_low(_is_low)


static func vector_from(data: Array) -> Vector3:
	return Vector3(data[0], data[1], data[2])


static func _to_json(value: Variant) -> Variant:
	if value is Vector3:
		var vector: Vector3 = value
		return [vector.x, vector.y, vector.z]
	return value


func _tick_timers(real_delta: float, delta: float) -> void:
	_jump_buffer = maxf(_jump_buffer - real_delta, 0.0)
	if hook.refire > 0.0:
		# A press during the delay waits for it instead of getting lost.
		hook.refire = maxf(hook.refire - real_delta, 0.0)
	else:
		_hook_buffer = maxf(_hook_buffer - real_delta, 0.0)
	_interact_buffer = maxf(_interact_buffer - real_delta, 0.0)
	_bounce_left = maxf(_bounce_left - real_delta, 0.0)
	if _input.is_just_pressed(Controls.GameButton.JUMP):
		_jump_buffer = values.jump_buffer_s
	if _input.is_just_pressed(Controls.GameButton.HOOK):
		_hook_buffer = values.jump_buffer_s
	if _input.is_just_pressed(Controls.GameButton.INTERACT):
		_interact_buffer = INTERACT_BUFFER_S
	_coyote = maxf(_coyote - delta, 0.0)
	_since_boost += delta
	_wall_age += delta
	dash_charge = minf(dash_charge + delta / values.dash_recharge_s, values.dash_charges)
	for rid: RID in _passing.keys():
		_passing[rid] -= delta
		if _passing[rid] <= 0.0:
			_passing.erase(rid)

# --- Actions: what a button press starts ---


func _act() -> void:
	if _interact_buffer > 0.0 and vehicle_in_reach() != null:
		_enter_vehicle(vehicle_in_reach())
		return
	if state == State.MANTLE:
		return
	if _input.is_just_pressed(Controls.GameButton.DASH) and dash_charge >= 1.0:
		_start_dash()
	if _hook_buffer > 0.0:
		_try_hook()
	elif hook.is_pulling() and not _input.is_held(Controls.GameButton.HOOK):
		_release_hook()
	if _input.is_just_pressed(Controls.GameButton.CROUCH):
		_press_crouch()
	if _jump_buffer > 0.0:
		_try_jump()
	if _can_cut_jump and not _input.is_held(Controls.GameButton.JUMP):
		_can_cut_jump = false
		if velocity.y > 0.0:
			velocity.y *= values.jump_cut
	var is_crouching: bool = _input.is_held(Controls.GameButton.CROUCH)
	if state == State.GROUND and is_crouching:
		_start_slide_or_crouch()
	elif (state == State.SLIDE or state == State.CROUCH) and not is_crouching:
		state = State.GROUND
	_update_height()


func _try_jump() -> void:
	if hook.is_pulling():
		if state == State.DASH:
			velocity = _dash_exit()
		_release_hook()
		if not _try_wall_jump():
			_leave_ground()
			_finish_jump(maxf(velocity.y, 0.0) + values.hook_jump_boost)
		return
	if grounded or _coyote > 0.0:
		if state == State.DASH:
			velocity = _dash_exit()
			if grounded:
				velocity = _flat(_dash_direction).normalized() * _dash_speed
		_leave_ground()
		if _bounce_left > 0.0:
			var height: float = values.jump_height + _bounce_fall * values.slam_bounce_share
			height = minf(height, values.slam_bounce_max)
			_finish_jump(maxf(velocity.y, 0.0) + sqrt(2.0 * values.gravity * height))
			bounced.emit(height)
			return
		_finish_jump(maxf(velocity.y, 0.0) + values.jump_speed())
		_can_cut_jump = true
	elif state != State.DASH or _wall_age < WALL_MEMORY_S:
		_try_wall_jump()


func _finish_jump(rise: float) -> void:
	velocity.y = rise
	state = State.AIR
	# The jump keeps what the dash gave.
	_dash_floor = 0.0
	_coyote = 0.0
	_jump_buffer = 0.0
	_bounce_left = 0.0
	jumped.emit()


func _try_wall_jump() -> bool:
	if wall_jumps_left <= 0:
		return false
	if _wall_age > WALL_MEMORY_S and not _find_wall():
		return false
	wall_jumps_left -= 1
	var into: float = minf(velocity.dot(_wall_normal), 0.0)
	velocity -= _wall_normal * into
	# Give back part of the speed that the wall took.
	var bounce: float = maxf(_wall_speed, -into) * values.wall_jump_bounce
	velocity += _wall_normal * maxf(values.wall_jump_push, bounce)
	_wall_age = 100.0
	_finish_jump(maxf(velocity.y, values.wall_jump_up))
	wall_jumped.emit()
	return true


func _find_wall() -> bool:
	var closest: float = INF
	for i: int in 8:
		var direction: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var hit: PhysicsTestMotionResult3D = _sweep(
			global_position,
			direction * values.wall_jump_reach,
		)
		if hit == null or not _is_wall(hit.get_collision_normal()):
			continue
		if hit.get_travel().length() < closest:
			closest = hit.get_travel().length()
			_wall_normal = _flat(hit.get_collision_normal()).normalized()
			_wall_speed = 0.0
	return closest < INF


## On a rope, a dash redirects the swing: the rope stays and pulls again afterward.
func _start_dash() -> void:
	if not hook.is_pulling():
		_release_hook()
	dash_charge -= 1.0
	_dash_direction = _aimed_dash()
	if _floor_body != null:
		# Off a moving floor, the dash builds on the floor's speed.
		_leave_ground()
	var is_whole: bool = grounded or hook.is_pulling()
	var speed: float = velocity.length() if is_whole else horizontal_speed()
	var room: float = maxf(1.0 - speed / values.dash_soft_cap, 0.0)
	_dash_speed = maxf(speed + values.dash_boost * room, values.dash_speed)
	_dash_floor = maxf(speed, values.run_speed)
	# A dash stops a fall but only pauses a rise.
	_dash_rise = 0.0 if grounded else maxf(velocity.y, 0.0)
	_dash_left = values.dash_duration_s
	_can_cut_jump = false
	if grounded and _dash_direction.y > 0.0:
		_leave_ground()
	state = State.DASH
	dashed.emit()


## The dash goes where the camera points, or where the stick points relative to the camera. On the
## ground it stays there unless the player clearly looks up.
func _aimed_dash() -> Vector3:
	var move: Vector3 = Vector3(_input.move.x, 0.0, -_input.move.y)
	if move.length() < 0.1:
		move = Vector3.FORWARD
	var direction: Vector3 = (view_basis() * move).normalized()
	if grounded and direction.y < sin(deg_to_rad(values.dash_lift_deg)):
		return move.rotated(Vector3.UP, yaw).normalized()
	return direction


## The velocity a dash in the air leaves behind. Only part of a climb is kept, so dashes do not
## replace the hook as the way up.
func _dash_exit() -> Vector3:
	var exit: Vector3 = _dash_direction * _dash_speed
	if exit.y > 0.0:
		exit.y *= values.dash_rise_keep
	exit.y = maxf(exit.y, _dash_rise) if _dash_direction.y > -0.1 else exit.y
	return exit


func _end_dash() -> void:
	if hook.is_pulling():
		_leave_ground()
		_coyote = 0.0
		_dash_floor = 0.0
		state = State.HOOK
	elif grounded:
		state = State.GROUND
		if _input.is_held(Controls.GameButton.CROUCH):
			_start_slide_or_crouch()
	else:
		state = State.AIR
		velocity.y = _dash_exit().y


func _press_crouch() -> void:
	if grounded:
		if state == State.DASH:
			_release_hook()
			_start_slide_or_crouch()
		return
	if state == State.SLAM:
		return
	if _sweep(global_position, Vector3.DOWN * values.slam_min_height) != null:
		return
	_release_hook()
	state = State.SLAM
	_slam_from = global_position.y
	_can_cut_jump = false
	velocity.y = minf(velocity.y, -values.slam_speed)


## Crouch on the ground: a slide if there is speed or a direction for one, otherwise a crouch.
func _start_slide_or_crouch(bonus: float = 0.0) -> void:
	var speed: float = velocity.length()
	var wish: Vector3 = _wish()
	if speed < values.slide_min_speed:
		# Running speed is nearly instant anyway, so a slide may start from it at once.
		var is_fresh: bool = bonus > 0.0 or _input.is_just_pressed(Controls.GameButton.CROUCH)
		if not is_fresh or wish.length() < 0.5:
			state = State.CROUCH
			_update_height()
			return
		velocity = _along(floor_normal, wish) * values.run_speed
		speed = values.run_speed
	var charge: float = clampf(_since_boost / values.slide_boost_recharge_s, 0.0, 1.0)
	var room: float = maxf(1.0 - speed / values.slide_soft_cap, 0.0)
	# Squared, so mashing earns much less than waiting.
	velocity *= 1.0 + (values.slide_boost * charge * charge + bonus) * room / speed
	_since_boost = 0.0
	_slide_time = 0.0
	_dash_floor = 0.0
	state = State.SLIDE
	_update_height()
	slide_started.emit()


func _try_hook() -> void:
	if hook.refire > 0.0 or hook.attached != GrappleHook.Kind.NONE:
		return
	hook.aim(self)
	if hook.target.kind == GrappleHook.Kind.NONE:
		return
	_hook_buffer = 0.0
	hook.attach()
	if hook.is_pulling():
		_leave_ground()
		_coyote = 0.0
		_dash_floor = 0.0
		_can_cut_jump = false
		wall_jumps_left = int(values.wall_jumps)
		state = State.HOOK
		var toward: Vector3 = chest().direction_to(hook.anchor())
		var speed: float = (velocity - hook.anchor_velocity()).dot(toward)
		velocity += toward * maxf(values.hook_kick - maxf(speed, 0.0), 0.0)
	hook_attached.emit(hook.attached)


func _release_hook() -> void:
	if hook.attached == GrappleHook.Kind.NONE:
		return
	hook.release()
	if state == State.HOOK:
		state = State.AIR
	hook_released.emit()

# --- Vehicles ---


func _enter_vehicle(target: Vehicle) -> void:
	_release_hook()
	_leave_ground()
	_interact_buffer = 0.0
	_coyote = 0.0
	vehicle = target
	state = State.VEHICLE
	_collision.disabled = true
	_set_low(false)
	_ride()


func _ride() -> void:
	if not is_instance_valid(vehicle) or not vehicle.is_inside_tree():
		_leave_vehicle()
		return
	global_position = vehicle.seat_position()
	velocity = vehicle.velocity
	if _hook_buffer > 0.0 and hook.target.kind != GrappleHook.Kind.NONE and hook.refire <= 0.0:
		_leave_vehicle()
		_try_hook()
	elif _jump_buffer > 0.0:
		_leave_vehicle()
		_finish_jump(maxf(velocity.y, 0.0) + values.jump_speed())
	elif _interact_buffer > 0.0:
		_interact_buffer = 0.0
		_leave_vehicle()


## Keeps the vehicle's velocity, so leaving at speed is a move of its own.
func _leave_vehicle() -> void:
	if state != State.VEHICLE:
		return
	if is_instance_valid(vehicle):
		_passing[vehicle.get_rid()] = PASS_THROUGH_S
	vehicle = null
	state = State.AIR
	_collision.disabled = false
	wall_jumps_left = int(values.wall_jumps)
	global_position += Vector3.UP * VEHICLE_EXIT_HEIGHT

# --- Simulation: how each state moves ---


## Splits the tick where a timed state ends, so results do not depend on the tick rate.
func _advance_all(delta: float) -> void:
	var left: float = delta
	while left > 1e-6:
		var step: float = left
		if state == State.DASH:
			step = clampf(_dash_left, 1e-6, left)
		elif state == State.MANTLE:
			step = clampf(_mantle_duration - _mantle_time, 1e-6, left)
		elif state == State.SLIDE and _slide_time < values.slide_glide_s:
			step = clampf(values.slide_glide_s - _slide_time, 1e-6, left)
		_advance(step)
		left -= step


func _advance(delta: float) -> void:
	if state == State.MANTLE:
		_climb(delta)
		return
	var before: Vector3 = velocity
	match state:
		State.GROUND:
			_run(delta)
		State.CROUCH:
			velocity = velocity.move_toward(
				_along(floor_normal, _wish()) * _wish().length() * values.crouch_speed,
				values.ground_stop * delta,
			)
		State.SLIDE:
			_slide(delta)
		State.AIR:
			_fall(delta)
		State.SLAM:
			velocity.y = minf(velocity.y, -values.slam_speed)
			_steer_air(delta)
		State.HOOK:
			before = _swing(before, delta)
		State.DASH:
			before = _along(floor_normal, _flat(_dash_direction)) * _dash_speed
			if not grounded:
				before = _dash_direction * _dash_speed
			velocity = before
			_dash_left -= delta
	# The average of both velocities is exact under constant acceleration, at any tick rate.
	_move((before + velocity) * 0.5 * delta)
	if grounded:
		_follow_floor()
	if state == State.DASH and _dash_left <= 1e-6:
		_end_dash()
	_update_height()


func _run(delta: float) -> void:
	var wish: Vector3 = _along(floor_normal, _wish()) * _wish().length()
	var speed: float = velocity.length()
	if speed <= values.run_speed + 0.01:
		var rate: float = values.ground_acceleration if wish != Vector3.ZERO else values.ground_stop
		velocity = velocity.move_toward(wish * values.run_speed, rate * delta)
		_dash_floor = 0.0
		return
	if wish == Vector3.ZERO:
		velocity = velocity.move_toward(Vector3.ZERO, values.ground_stop * delta)
		return
	velocity = _steer(velocity, wish, values.ground_acceleration, delta)
	_settle_dash(delta)
	_decay_speed(values.overspeed_decay, values.run_speed, delta)


func _slide(delta: float) -> void:
	var speed: float = velocity.length()
	if speed <= values.crouch_speed:
		state = State.CROUCH
		return
	var direction: Vector3 = velocity / speed
	var wish: Vector3 = _along(floor_normal, _wish()) * _wish().length()
	var side: Vector3 = wish - direction * wish.dot(direction)
	var turn: float = side.length() * values.slide_turn_rate * delta
	direction = (direction + side.normalized() * tan(turn)).normalized()
	var pull: float = (Vector3.DOWN * values.gravity * values.slide_slope_pull).dot(direction)
	var friction: float = values.slide_glide_friction
	# Going downhill, the low friction lasts.
	if pull <= friction and _slide_time >= values.slide_glide_s:
		friction = values.slide_end_friction
	_slide_time += delta
	velocity = direction * maxf(speed + (pull - friction) * delta, 0.0)


func _fall(delta: float) -> void:
	if velocity.y > -values.max_fall_speed:
		velocity.y = maxf(velocity.y - values.gravity * delta, -values.max_fall_speed)
	_steer_air(delta)


func _steer_air(delta: float) -> void:
	var flat: Vector3 = _flat(velocity)
	flat = _steer(flat, _wish(), values.ground_acceleration * values.air_control, delta)
	velocity = Vector3(flat.x, velocity.y, flat.z)
	_settle_dash(delta)
	_decay_speed(values.air_drag, values.run_speed, delta)


## Pulls the player along the rope. Returns the velocity at the start of the tick, turned the same
## way as the end velocity, so the path follows the rope's arc at any tick rate.
func _swing(before: Vector3, delta: float) -> Vector3:
	var drift: Vector3 = hook.anchor_velocity()
	var to: Vector3 = hook.anchor() - chest()
	var distance: float = maxf(to.length(), 0.001)
	var toward: Vector3 = to / distance
	velocity.y -= values.gravity * values.hook_gravity * delta
	var flat: Vector3 = _steer(_flat(velocity), _wish(), values.hook_steer, delta)
	velocity = Vector3(flat.x, velocity.y, flat.z) - drift
	before -= drift
	var near: float = minf(distance / HOOK_SLOW_RADIUS, 1.0)
	var reel: float = minf(values.hook_min_reel, values.hook_reel_speed) * near
	if velocity.dot(toward) < reel:
		# The rope is taut and shortens. It turns the player instead of taking speed.
		before = _on_rope(before, toward, reel)
		velocity = _on_rope(velocity, toward, reel)
		var tangent: Vector3 = velocity - toward * velocity.dot(toward)
		var angle: float = tangent.length() * delta / maxf(distance, 1.0)
		if angle > 0.0:
			velocity = velocity.rotated(tangent.cross(toward).normalized(), angle)
	# The pull fades toward its top speed, so there is no moment where it stops.
	var speed: float = velocity.length()
	var limit: float = maxf(values.hook_reel_speed * near, 0.1)
	var missing: float = limit - velocity.dot(toward)
	if missing > 0.0:
		var pull: float = values.hook_pull * minf(missing / limit, 1.0) * delta
		velocity += toward * minf(pull, missing)
		var gained: float = velocity.length() - speed
		if gained > 0.0:
			var room: float = maxf(1.0 - speed / values.hook_soft_cap, 0.0)
			velocity = velocity.limit_length(speed + gained * room)
	if hook.attached == GrappleHook.Kind.VEHICLE and near < 1.0:
		# Settle next to the vehicle instead of circling it.
		velocity = velocity.limit_length(values.hook_reel_speed * near)
	velocity += drift
	return before + drift


## Turns a velocity until it closes in on the anchor at [param reel], and keeps its length.
static func _on_rope(from: Vector3, toward: Vector3, reel: float) -> Vector3:
	var around: Vector3 = from - toward * from.dot(toward)
	var speed: float = from.length()
	if around.length() < TURN_MIN_SPEED or speed <= reel:
		return around + toward * reel
	return around.normalized() * sqrt(speed * speed - reel * reel) + toward * reel


func _climb(delta: float) -> void:
	_mantle_time += delta
	var progress: float = minf(_mantle_time / _mantle_duration, 1.0)
	var at: Vector3 = _mantle_from.lerp(_mantle_to, maxf(progress * 3.0 - 2.0, 0.0))
	at.y = lerpf(_mantle_from.y, _mantle_to.y, minf(progress * 1.5, 1.0))
	global_position = at
	if progress >= 1.0:
		state = State.GROUND
		grounded = true
		floor_normal = Vector3.UP
		wall_jumps_left = int(values.wall_jumps)
		_follow_floor()
		if grounded and _input.is_held(Controls.GameButton.CROUCH):
			_start_slide_or_crouch()


## Turns [param from] toward [param wish] without changing its length, except to speed up to
## running speed or to brake when steering backward.
func _steer(from: Vector3, wish: Vector3, acceleration: float, delta: float) -> Vector3:
	if wish == Vector3.ZERO:
		return from
	var speed: float = from.length()
	if speed < TURN_MIN_SPEED:
		return from.move_toward(wish * values.run_speed, acceleration * delta)
	var direction: Vector3 = from / speed
	var along: float = wish.dot(direction)
	var side: Vector3 = wish - direction * along
	if side.length() > 0.001:
		var angle: float = minf(
			acceleration * side.length() / speed * delta,
			direction.angle_to(wish),
		)
		direction = direction * cos(angle) + side.normalized() * sin(angle)
	var target: float = values.run_speed * wish.length()
	if along < 0.0:
		speed = maxf(speed + along * acceleration * delta, 0.0)
	elif speed < target:
		speed = minf(speed + along * acceleration * delta, target)
	return direction * speed


## Lets the extra speed of a dash fade unless a jump, slide or hook claimed it.
func _settle_dash(delta: float) -> void:
	if _dash_floor <= 0.0:
		return
	_decay_speed(values.dash_decay, _dash_floor, delta)
	if horizontal_speed() <= _dash_floor + 0.5:
		_dash_floor = 0.0


## Moves horizontal speed above [param base] toward it. On a slope, all of the speed scales.
func _decay_speed(rate: float, base: float, delta: float) -> void:
	var speed: float = velocity.length() if grounded else horizontal_speed()
	if speed <= base:
		return
	var share: float = (base + (speed - base) * exp(-rate * delta)) / speed
	velocity = Vector3(
		velocity.x * share,
		velocity.y * (share if grounded else 1.0),
		velocity.z * share,
	)

# --- Collision ---


func _move(motion: Vector3) -> void:
	for i: int in MAX_BOUNCES:
		if motion.length_squared() < 1e-12:
			return
		var hit: PhysicsTestMotionResult3D = _sweep(global_position, motion)
		if hit == null:
			global_position += motion
			return
		global_position += hit.get_travel()
		motion = hit.get_remainder()
		var normal: Vector3 = hit.get_collision_normal()
		if _knock_away(hit, normal):
			continue
		if _is_floor(normal):
			if grounded:
				motion = _redirect(motion, normal)
				velocity = _redirect(velocity, normal)
				floor_normal = normal
			elif velocity.dot(normal) < 0.0:
				# The rest of the tick follows the new surface.
				motion = motion.slide(normal)
				_land(normal, hit.get_collider())
			else:
				motion = motion.slide(normal)
			continue
		if _is_wall(normal):
			if _try_ledge(normal):
				if state == State.MANTLE:
					return
				continue
			if grounded:
				# Too steep to walk on, so it must not lift the player.
				normal = _flat(normal).normalized()
			_touch_wall(normal)
		motion = motion.slide(normal)
		velocity = velocity.slide(normal)


## Returns the first hit of the player's shape on the way, or null.
func _sweep(from: Vector3, motion: Vector3) -> PhysicsTestMotionResult3D:
	var query: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
	query.from = Transform3D(global_basis, from)
	query.motion = motion
	query.margin = MARGIN
	query.exclude_bodies = _passing.keys()
	var result: PhysicsTestMotionResult3D = PhysicsTestMotionResult3D.new()
	return result if PhysicsServer3D.body_test_motion(get_rid(), query, result) else null


func _touch_wall(normal: Vector3) -> void:
	var into: float = -velocity.dot(normal)
	if _wall_age > WALL_MEMORY_S or into > _wall_speed or not normal.is_equal_approx(_wall_normal):
		_wall_speed = maxf(into, 0.0)
	_wall_normal = _flat(normal).normalized()
	_wall_age = 0.0


## A fast player goes through light objects and takes them along.
func _knock_away(hit: PhysicsTestMotionResult3D, normal: Vector3) -> bool:
	var body: RigidBody3D = hit.get_collider() as RigidBody3D
	if body == null or not body.is_in_group(GrappleHook.YANK_GROUP):
		return false
	if -velocity.dot(normal) < values.knock_min_speed or _is_floor(normal):
		return false
	body.sleeping = false
	body.linear_velocity = velocity * 1.1 + Vector3.UP * 4.0
	_passing[body.get_rid()] = PASS_THROUGH_S
	knocked.emit(body, velocity.length())
	return true


## Climbs a low ledge behind the wall just hit: small steps at once, higher ones with a mantle.
func _try_ledge(normal: Vector3) -> bool:
	var into: Vector3 = -_flat(normal).normalized()
	if velocity.dot(into) < 0.2 or state == State.SLAM:
		return false
	var reach: float = values.mantle_height + 0.05
	var up: PhysicsTestMotionResult3D = _sweep(global_position, Vector3.UP * reach)
	var rise: float = reach if up == null else up.get_travel().y
	var above: Vector3 = global_position + Vector3.UP * rise
	if _sweep(above, into * LEDGE_DEPTH) != null:
		return false
	var over: Vector3 = above + into * LEDGE_DEPTH
	var down: PhysicsTestMotionResult3D = _sweep(over, Vector3.DOWN * rise)
	if down == null or not _is_floor(down.get_collision_normal()):
		return false
	var height: float = rise + down.get_travel().y
	if height < 0.01 or height > values.mantle_height:
		return false
	if height <= values.step_height and state != State.HOOK:
		global_position.y += height + MARGIN
		stepped.emit(height)
		return true
	_release_hook()
	_leave_ground()
	_coyote = 0.0
	_mantle_from = global_position
	_mantle_to = over + down.get_travel()
	_mantle_time = 0.0
	_mantle_duration = maxf(height / values.mantle_speed, 0.02)
	velocity.y = 0.0
	state = State.MANTLE
	return true


func _land(normal: Vector3, floor_body: Object) -> void:
	var impact: float = -velocity.y
	var fall: float = _slam_from - global_position.y
	wall_jumps_left = int(values.wall_jumps)
	if state == State.HOOK:
		if chest().distance_to(hook.anchor()) > HOOK_ARRIVE_DISTANCE:
			velocity = velocity.slide(normal)
			return
		_release_hook()
	_stand_on(floor_body)
	velocity = velocity.slide(normal)
	grounded = true
	floor_normal = normal
	_can_cut_jump = false
	landed.emit(impact)
	if state == State.DASH:
		# Straight into the floor there is nowhere left to go.
		if _flat(_dash_direction).length() < 0.3:
			_dash_left = 0.0
		return
	var is_slam: bool = state == State.SLAM
	state = State.GROUND
	if is_slam:
		_bounce_left = values.slam_bounce_window_s
		_bounce_fall = maxf(fall, 0.0)
		_shockwave(fall)
	if _input.is_held(Controls.GameButton.CROUCH):
		_start_slide_or_crouch(maxf(fall, 0.1) * values.slam_slide_bonus if is_slam else 0.0)


## Stays on the floor over crests and small steps, unless the player is fast enough to take off.
func _follow_floor() -> void:
	var from: Vector3 = global_position
	var hit: PhysicsTestMotionResult3D = _sweep(from, Vector3.DOWN * values.snap_distance)
	if hit == null:
		# A sweep that starts in contact with a slope can miss it. Look again from just above.
		from += Vector3.UP * SNAP_RETRY_HEIGHT
		hit = _sweep(from, Vector3.DOWN * (values.snap_distance + SNAP_RETRY_HEIGHT))
	if hit != null:
		var normal: Vector3 = hit.get_collision_normal()
		if _is_floor(normal) and velocity.dot(normal) <= values.ground_release_speed:
			global_position = from + hit.get_travel()
			_stand_on(hit.get_collider())
			if not normal.is_equal_approx(floor_normal):
				velocity = _redirect(velocity, normal)
				floor_normal = normal
			return
	_leave_ground()
	if state != State.DASH:
		state = State.AIR


## Changes what the player stands on, and makes `velocity` relative to it.
func _stand_on(collider: Object) -> void:
	var body: Node3D = null
	var moving: Vector3 = Vector3.ZERO
	if collider is Vehicle:
		body = collider
		moving = (collider as Vehicle).velocity
	elif collider is RigidBody3D and not (collider as Node).is_in_group(GrappleHook.YANK_GROUP):
		body = collider
		moving = (collider as RigidBody3D).linear_velocity
	if body != _floor_body:
		velocity += _floor_velocity - moving
		_floor_body = body
	_floor_velocity = moving


## Moves along with whatever is underfoot.
func _ride_floor() -> void:
	if not is_instance_valid(_floor_body):
		_floor_body = null
	if _floor_body == null or not grounded:
		return
	var body: RID = (_floor_body as PhysicsBody3D).get_rid()
	var motion: Vector3 = _floor_body.global_transform * _floor_local - global_position
	# Walls stop the player, but the floor itself must not.
	_passing[body] = 1.0
	var hit: PhysicsTestMotionResult3D = _sweep(global_position, motion)
	_passing.erase(body)
	global_position += motion if hit == null else hit.get_travel()


## Leaving a moving floor keeps its velocity.
func _leave_ground() -> void:
	velocity += _floor_velocity
	_floor_velocity = Vector3.ZERO
	_floor_body = null
	if grounded:
		_coyote = values.coyote_time_s
	grounded = false
	floor_normal = Vector3.UP


func _shockwave(fall: float) -> void:
	var radius: float = slam_radius(fall)
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = radius
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = global_position
	query.exclude = [get_rid()]
	var strength: float = values.slam_push * sqrt(radius / values.slam_radius_min)
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 128):
		var body: RigidBody3D = hit["collider"] as RigidBody3D
		if body == null or not body.is_in_group(GrappleHook.YANK_GROUP):
			continue
		var out: Vector3 = _flat(body.global_position - global_position).normalized()
		body.sleeping = false
		body.apply_central_impulse((out * 0.6 + Vector3.UP) * strength * body.mass)
	slammed.emit(global_position, fall)

# --- Shape and helpers ---


func _update_height() -> void:
	var wants_low: bool = state == State.SLIDE or state == State.CROUCH
	if wants_low == _is_low:
		return
	if not wants_low:
		var room: Vector3 = Vector3.UP * (STAND_HEIGHT - LOW_HEIGHT)
		if _sweep(global_position, room) != null:
			# No room to stand up.
			if state == State.GROUND and velocity.length() <= values.crouch_speed:
				state = State.CROUCH
			return
	_set_low(wants_low)


func _set_low(low: bool) -> void:
	_is_low = low
	_shape.height = _height()
	_collision.position.y = _height() / 2.0


func _height() -> float:
	return LOW_HEIGHT if _is_low else STAND_HEIGHT


## The horizontal direction the player asks for, with the stick's strength as its length.
func _wish() -> Vector3:
	return Vector3(_input.move.x, 0.0, -_input.move.y).rotated(Vector3.UP, yaw).limit_length()


func _facing() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


func _is_floor(normal: Vector3) -> bool:
	return normal.y >= cos(deg_to_rad(values.floor_max_angle_deg))


func _is_wall(normal: Vector3) -> bool:
	return not _is_floor(normal) and normal.y > -0.3


static func _flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x, 0.0, vector.z)


## The unit direction on a floor that looks like [param direction] from above.
static func _along(normal: Vector3, direction: Vector3) -> Vector3:
	return (direction + Vector3.DOWN * direction.dot(normal) / normal.y).normalized()


## Turns a vector along a surface and keeps its length.
static func _redirect(vector: Vector3, normal: Vector3) -> Vector3:
	return vector.slide(normal).normalized() * vector.length()


func _fly(delta: float) -> void:
	_leave_vehicle()
	_release_hook()
	_leave_ground()
	state = State.AIR
	var direction: Vector3 = view_basis() * Vector3(_input.move.x, 0.0, -_input.move.y)
	direction.y += float(_input.is_held(Controls.GameButton.JUMP))
	direction.y -= float(_input.is_held(Controls.GameButton.CROUCH))
	var target: Vector3 = direction.limit_length() * values.noclip_speed
	velocity = velocity.lerp(target, 1.0 - exp(-FLY_ACCELERATION * delta))
	global_position += velocity * delta
