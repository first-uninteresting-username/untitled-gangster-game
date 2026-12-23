class_name CombatScenario
extends GutTest
## Base for fight tests: a floor, the player, bullets and a law without patrols, in real physics.

const BUTTONS: Dictionary = Controls.GameButton
const DELTA: float = 1.0 / 120.0

var world: Node3D
var player: PlayerBody
var combat: PlayerCombat
var shots: Projectiles
var law: Law

var _held: int = 0


func before_each() -> void:
	Save.reset()
	world = add_child_autofree(Node3D.new())
	box(Vector3(0.0, -0.5, 0.0), Vector3(400.0, 1.0, 400.0))
	shots = Projectiles.new()
	world.add_child(shots)
	law = Law.create([], [])
	world.add_child(law)
	player = (load("res://src/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	combat = player.combat
	# The test drives both.
	player.set_physics_process(false)
	combat.set_physics_process(false)
	_held = 0
	await wait_physics_frames(3)


func after_each() -> void:
	player.slow_motion.set_active(false)
	Tuning.reload()
	Cheats.reset()
	Save.reset()
	assert_eq(Engine.time_scale, 1.0, "a scenario leaves normal speed behind")


func box(center: Vector3, size: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	var collision: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.position = center
	world.add_child(body)


func add_cop(at: Vector3) -> Cop:
	return _add(Law.GUNNER_TAG, at)


func add_rusher(at: Vector3) -> Cop:
	return _add(CopFactory.RUSHER_TAG, at)


func _add(tag: String, at: Vector3) -> Cop:
	var cop: Cop = CopFactory.create(Content.query(tag)[0])
	cop.position = at + Vector3.UP * 0.92
	law.add_child(cop)
	return cop


## Runs the game for some time. [param script] gets the time and the frame to fill in.
func play(seconds: float, script: Callable = Callable()) -> void:
	for tick: int in ceili(seconds / DELTA):
		var frame: InputFrame = InputFrame.new()
		if script.is_valid():
			script.call(tick * DELTA, frame)
		frame.pressed = frame.held & ~_held
		_held = frame.held
		player.simulate(frame, DELTA)
		combat.simulate(frame, DELTA)
		await get_tree().physics_frame


func hold(frame: InputFrame, button: Controls.GameButton, when: bool = true) -> void:
	if when:
		frame.held |= 1 << button


## Presses again and again, for weapons that fire once per press.
func tap(frame: InputFrame, button: Controls.GameButton, t: float) -> void:
	hold(frame, button, fmod(t, 0.3) < 0.1)


func look_at_point(point: Vector3) -> void:
	var to: Vector3 = point - player.eye()
	player.yaw = atan2(-to.x, -to.z)
	player.pitch = atan2(to.y, Vector2(to.x, to.z).length())


func hurt_player(amount: float) -> void:
	Damage.deal(player, Damage.create(null, amount, player.chest(), Vector3.ZERO, []))
