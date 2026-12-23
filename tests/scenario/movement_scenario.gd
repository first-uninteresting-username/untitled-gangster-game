class_name MovementScenario
extends GutTest
## Base for movement scenarios: builds a small world and plays scripted input into the player at
## several tick rates, faster than real time.

const RATES: Array[int] = [60, 120, 240]

## SPEC.md section 14: results at different rates must agree within 2%.
const TOLERANCE: float = 0.02

const BUTTONS: Dictionary = Controls.GameButton


## What happened in one run.
class Run:
	extends RefCounted

	var end: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO
	var highest: float = -INF
	var top_speed: float = 0.0
	var states: Array[PlayerBody.State] = []
	var speed_at: Dictionary[float, float] = { }


	func horizontal_speed() -> float:
		return Vector2(velocity.x, velocity.z).length()


var world: Node3D
var player: PlayerBody
var crafts: Array[TestCraft] = []

var _held: int = 0


func before_each() -> void:
	world = Node3D.new()
	add_child_autofree(world)
	crafts.clear()
	box(Vector3(0.0, -0.5, 0.0), Vector3(1200.0, 1.0, 1200.0))
	player = (load("res://src/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	# The scenario drives the simulation itself.
	player.set_physics_process(false)


func after_each() -> void:
	Tuning.reload()
	Cheats.reset()
	assert_eq(Engine.time_scale, 1.0, "a scenario leaves normal speed behind")


func box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var collision: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.position = center
	world.add_child(body)
	return body


## A slope whose surface passes through [param at] and falls by [param degrees] toward -Z.
func slope(at: Vector3, degrees: float, length: float = 400.0) -> void:
	var body: StaticBody3D = box(Vector3.ZERO, Vector3(60.0, 1.0, length))
	body.basis = Basis(Vector3.RIGHT, -deg_to_rad(degrees))
	body.position = at - body.basis.y * 0.5


func craft(at: Vector3, radius: float, speed: float) -> TestCraft:
	var made: TestCraft = TestCraft.create(at, radius, speed)
	world.add_child(made)
	made.set_physics_process(false)
	crafts.append(made)
	return made


## Lets the physics server see new bodies.
func settle() -> void:
	await wait_physics_frames(2)


## Runs [param script] for [param seconds] of real time. It receives the time and the frame to
## fill in; `pressed` is worked out from `held`.
func play(
	from: Vector3,
	seconds: float,
	script: Callable,
	rate: int = 120,
	velocity: Vector3 = Vector3.ZERO,
) -> Run:
	_reset(from, velocity)
	var run: Run = Run.new()
	run.highest = from.y
	for tick: int in roundi(seconds * rate):
		var frame: InputFrame = InputFrame.new()
		# Slightly late, so rounding cannot move an input to another tick at one of the rates.
		script.call(float(tick) / rate + 1e-5, frame)
		frame.pressed = frame.held & ~_held
		_held = frame.held
		for each: TestCraft in crafts:
			each.advance(Engine.time_scale / rate)
		player.simulate(frame, 1.0 / rate)
		run.highest = maxf(run.highest, player.global_position.y)
		run.top_speed = maxf(run.top_speed, player.horizontal_speed())
		run.speed_at[float(tick + 1) / rate] = player.horizontal_speed()
		if run.states.is_empty() or run.states[-1] != player.state:
			run.states.append(player.state)
	run.end = player.global_position
	run.velocity = player.velocity
	player.slow_motion.set_active(false)
	return run


## Plays the same script at every rate, checks that they agree, and returns the 120 Hz run.
func play_all(
	from: Vector3,
	seconds: float,
	script: Callable,
	velocity: Vector3 = Vector3.ZERO,
) -> Run:
	var runs: Dictionary[int, Run] = { }
	for rate: int in RATES:
		runs[rate] = play(from, seconds, script, rate, velocity)
	var base: Run = runs[120]
	for rate: int in RATES:
		var run: Run = runs[rate]
		var path: float = maxf(base.end.distance_to(from), 1.0)
		assert_lt(run.end.distance_to(base.end) / path, TOLERANCE, "end position at %d Hz" % rate)
		assert_almost_eq(
			run.horizontal_speed(),
			base.horizontal_speed(),
			maxf(base.horizontal_speed(), 1.0) * TOLERANCE,
			"end speed at %d Hz" % rate,
		)
		var climb: float = maxf(base.highest - from.y, 1.0)
		assert_almost_eq(run.highest, base.highest, climb * TOLERANCE, "height at %d Hz" % rate)
	return base


func hold(frame: InputFrame, button: Controls.GameButton, when: bool = true) -> void:
	if when:
		frame.held |= 1 << button


## Turns the view to a point within this tick.
func look_at_point(frame: InputFrame, point: Vector3) -> void:
	var to: Vector3 = point - player.view_origin()
	frame.look.x = wrapf(atan2(-to.x, -to.z) - player.yaw, -PI, PI)
	frame.look.y = atan2(to.y, Vector2(to.x, to.z).length()) - player.pitch


func _reset(from: Vector3, velocity: Vector3) -> void:
	_held = 0
	for each: TestCraft in crafts:
		each.set("_angle", 0.0)
		each.advance(1e-6)
	var fresh: PlayerBody = PlayerBody.new()
	player.teleport(from)
	for field: StringName in PlayerBody.STATE_FIELDS:
		player.set(field, fresh.get(field))
	fresh.free()
	player.hook.refire = 0.0
	player.set("_passing", { } as Dictionary[RID, float])
	player.refill()
	player.wall_jumps_left = int(player.values.wall_jumps)
	player.velocity = velocity
	# Start on the floor if there is one, instead of landing during the first tick.
	player.grounded = true
	player.state = PlayerBody.State.GROUND
	player.call("_follow_floor")
	player.set("_coyote", 0.0)
