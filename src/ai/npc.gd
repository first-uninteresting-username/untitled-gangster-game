class_name Npc
extends RigidBody3D
## The body of a person: walks, gets launched, tumbles, gets up and takes damage. Subclasses decide
## what to do in [method _think].
##
## It is a rigid body, so the hook, slams and blasts move it like any light object. The origin is at
## its center.

enum State {
	STANDING,
	LAUNCHED,
}

const GROUP: StringName = &"npc"
const GRAVITY_SCALE: float = 1.7
const ACCELERATION: float = 45.0
const TURN_RATE: float = 10.0
const REPATH_S: float = 0.4
const WAYPOINT_DISTANCE: float = 0.7
const GROUND_GAP: float = 0.25
const FALL_S: float = 0.25

## A velocity this far from what walking explains means that something threw the body.
const LAUNCH_CHANGE: float = 4.0

## Below this speed, a launched body can get up.
const REST_SPEED: float = 2.5
const FLASH_S: float = 0.07
const VOID_HEIGHT: float = -30.0

## How long a throw or hit explains what happens next, such as a fall.
const BLAME_S: float = 8.0

var content_id: String = ""
var state: State = State.STANDING
var health: Health
var size: Vector3 = Vector3.ONE
var stats: TuningGroup
var on_ground: bool = false

var _head_height: float = 1.4
var _visual: Node3D
var _numbers: TuningGroup = TuningGroup.new(Weapon.SHARED)

# Where to walk, and how fast. Not finite when standing still.
var _goal: Vector3 = Vector3.INF
var _speed: float = 0.0
var _path: PackedVector3Array = []
var _path_index: int = 0
var _repath_left: float = 0.0
var _facing: float = 0.0

var _expected: Vector3 = Vector3.ZERO
var _last_velocity: Vector3 = Vector3.ZERO
var _fall_time: float = 0.0
var _rest_time: float = 0.0
var _tumble: float = 0.0
var _flash_left: float = 0.0
var _blame: Node3D = null
var _blame_left: float = 0.0

# Leaving the rope changes the velocity without a crash.
var _was_yanked: bool = false


## Fills in a new body from a content entry of type "npc".
func setup(entry: Dictionary) -> void:
	content_id = entry["id"]
	stats = TuningGroup.new(content_id)
	size = PlayerBody.vector_from(entry["size"])
	_head_height = entry["head_height"]
	mass = entry["mass_kg"]
	health = Health.create(stats.number("health"))
	health.souls = int(stats.number("souls"))
	health.tags = ContentRegistry.tags_of(entry)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	add_child(health)
	var collision: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = size.x / 2.0
	capsule.height = size.y
	collision.shape = capsule
	add_child(collision)
	_visual = Content.create_asset(entry["asset"])
	# Models have their origin at the feet.
	_visual.position.y = -size.y / 2.0
	add_child(_visual)
	lock_rotation = true
	can_sleep = false
	gravity_scale = GRAVITY_SCALE
	contact_monitor = true
	max_contacts_reported = 4
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.0
	if Tags.any_match(health.tags, Prop.YANK_TAG):
		add_to_group(GrappleHook.YANK_GROUP)


func _enter_tree() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	if delta <= 0.0 or health.is_dead():
		return
	if global_position.y < VOID_HEIGHT:
		_fall_out_of_the_world()
		return
	_blame_left -= delta
	# The node's own value is only refreshed after the physics step.
	var velocity: Vector3 = PhysicsServer3D.body_get_state(
		get_rid(),
		PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY,
	)
	on_ground = _find_ground()
	if state == State.LAUNCHED:
		_tumble_on(velocity, delta)
	elif _is_thrown(velocity) or _is_falling(delta):
		launch(null)
	if state == State.STANDING:
		_think(delta)
		velocity = _walk(velocity, delta)
	if state == State.STANDING:
		linear_velocity = velocity
	_expected = velocity
	_last_velocity = velocity
	_update_visual(delta)


## Knocks the body off its feet. [param by] gets the credit for what follows, if given.
func launch(by: Node3D) -> void:
	if by != null:
		_blame = by
		_blame_left = BLAME_S
	_rest_time = 0.0
	if state == State.LAUNCHED:
		return
	state = State.LAUNCHED
	_tumble = 0.0
	physics_material_override.friction = 0.7
	stop()
	_on_launched()


func walk_to(point: Vector3, speed: float) -> void:
	_speed = speed
	if not _goal.is_finite() or _goal.distance_to(point) > 1.5:
		_repath_left = minf(_repath_left, 0.1)
	_goal = point


func stop() -> void:
	_goal = Vector3.INF
	_path = []


func has_arrived() -> bool:
	return not _goal.is_finite()


func turn_to(point: Vector3) -> void:
	var to: Vector3 = point - global_position
	if Vector2(to.x, to.z).length() > 0.1:
		_facing = atan2(-to.x, -to.z)


func chest() -> Vector3:
	return global_position + Vector3.UP * size.y * 0.15


## Whether a hit at [param at] is a headshot.
func is_head(at: Vector3) -> bool:
	return at.y - (global_position.y - size.y / 2.0) > _head_height


func muzzle() -> Vector3:
	return global_position + Vector3.UP * (1.3 - size.y / 2.0) + Vector3(0.3, 0.0, -0.75).rotated(
		Vector3.UP,
		_visual.rotation.y,
	)

# --- For subclasses ---


## One tick of decisions, only while standing.
func _think(_delta: float) -> void:
	pass


func _on_launched() -> void:
	pass

# --- Movement ---


func _walk(velocity: Vector3, delta: float) -> Vector3:
	var wish: Vector3 = Vector3.ZERO
	if _goal.is_finite():
		_repath_left -= delta
		if _repath_left <= 0.0:
			_repath_left = REPATH_S
			_find_path()
		wish = _next_direction() * _speed
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z).move_toward(wish, ACCELERATION * delta)
	return Vector3(flat.x, velocity.y, flat.z)


func _find_path() -> void:
	var map: RID = get_world_3d().navigation_map
	_path = []
	_path_index = 0
	# Before the first bake is ready, walk straight.
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		var feet: Vector3 = global_position + Vector3.DOWN * size.y / 2.0
		_path = NavigationServer3D.map_get_path(map, feet, _goal, true)
	if _path.is_empty():
		_path = [_goal]


func _next_direction() -> Vector3:
	while _path_index < _path.size():
		var to: Vector3 = _path[_path_index] - global_position
		to.y = 0.0
		if to.length() > WAYPOINT_DISTANCE:
			return to.normalized()
		_path_index += 1
	if not _path.is_empty():
		stop()
	return Vector3.ZERO


func _find_ground() -> bool:
	var to: Vector3 = global_position + Vector3.DOWN * (size.y / 2.0 + GROUND_GAP)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, to)
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _is_thrown(velocity: Vector3) -> bool:
	# Walking into something only ever takes speed away.
	return (
		velocity.distance_to(_expected) > LAUNCH_CHANGE
		and velocity.length() > _expected.length() + LAUNCH_CHANGE / 2.0
	)


func _is_falling(delta: float) -> bool:
	_fall_time = 0.0 if on_ground else _fall_time + delta
	return _fall_time > FALL_S


func _tumble_on(velocity: Vector3, delta: float) -> void:
	var is_yanked: bool = _is_yanked()
	if not is_yanked and not _was_yanked and get_contact_count() > 0:
		_crash(_last_velocity.length() - velocity.length())
	_was_yanked = is_yanked
	if health.is_dead():
		return
	_rest_time = _rest_time + delta if on_ground and velocity.length() < REST_SPEED else 0.0
	if _rest_time > stats.number("get_up_s"):
		state = State.STANDING
		_fall_time = 0.0
		physics_material_override.friction = 0.0


func _is_yanked() -> bool:
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	return player != null and player.hook.yanked() == self


## Losing [param speed] at once against something solid hurts.
func _crash(speed: float) -> void:
	var over: float = speed - _numbers.number("impact_min_speed")
	if over <= 0.0:
		return
	var amount: float = over * _numbers.number("impact_damage")
	var push: Vector3 = _last_velocity * mass * 0.5
	health.apply(Damage.create(_blamed(), amount, global_position, push, ["damage.impact"]))


func _fall_out_of_the_world() -> void:
	var tags: Array[String] = ["damage.impact"]
	health.apply(Damage.create(_blamed(), health.current, global_position, Vector3.ZERO, tags))


func _blamed() -> Node3D:
	return _blame if _blame_left > 0.0 and is_instance_valid(_blame) else null

# --- Reactions ---


func _on_damaged(hit: Damage) -> void:
	_blame = hit.source
	_blame_left = BLAME_S
	if Settings.flag("flashing_effects"):
		_flash_left = FLASH_S
		_set_overlay(true)


func _on_died(_hit: Damage) -> void:
	queue_free()


func _update_visual(delta: float) -> void:
	_visual.rotation.y = lerp_angle(_visual.rotation.y, _facing, 1.0 - exp(-TURN_RATE * delta))
	var lean: float = 0.0
	if state == State.LAUNCHED:
		_tumble += delta
		lean = clampf(_tumble * 6.0, 0.0, PI / 2.0)
	_visual.rotation.x = lerp_angle(_visual.rotation.x, lean, 1.0 - exp(-14.0 * delta))
	# Lying down, the body rests on the ground instead of floating at chest height.
	_visual.position.y = -size.y / 2.0 + 0.15 * sin(_visual.rotation.x)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_set_overlay(false)


func _set_overlay(is_on: bool) -> void:
	var material: StandardMaterial3D = null
	if is_on:
		material = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for part: Node in _visual.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).material_overlay = material
