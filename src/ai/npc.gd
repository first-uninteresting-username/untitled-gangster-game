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

## A flying body that hits someone passes on this much of its speed.
const BOWL_SPEED: float = 6.0
const BOWL_SHARE: float = 0.65
const BOWL_DAMAGE: float = 3.0

## Crouched people are this tall. The hat still shows over a low wall.
const CROUCH_HEIGHT: float = 1.35

## How long a throw or hit explains what happens next, such as a fall.
const BLAME_S: float = 8.0

var content_id: String = ""
var state: State = State.STANDING
var health: Health
var size: Vector3 = Vector3.ONE
var stats: TuningGroup
var on_ground: bool = false
var visual: PersonVisual

var _head_height: float = 1.4
var _shape: CapsuleShape3D
var _collision: CollisionShape3D
var _is_crouching: bool = false
var _stagger_left: float = 0.0
var _numbers: TuningGroup = TuningGroup.new(Weapon.SHARED)

# Where to walk, and how fast. Not finite when standing still.
var _goal: Vector3 = Vector3.INF
var _speed: float = 0.0
var _path: PackedVector3Array = []
var _path_index: int = 0
var _repath_left: float = 0.0

var _expected: Vector3 = Vector3.ZERO
var _last_velocity: Vector3 = Vector3.ZERO
var _fall_time: float = 0.0
var _rest_time: float = 0.0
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
	_collision = CollisionShape3D.new()
	_shape = CapsuleShape3D.new()
	_shape.radius = size.x / 2.0
	_shape.height = size.y
	_collision.shape = _shape
	add_child(_collision)
	visual = PersonVisual.create(Content.create_asset(entry["asset"]))
	# Models have their origin at the feet.
	visual.position.y = -size.y / 2.0
	add_child(visual)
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
	_stagger_left -= delta
	if state == State.STANDING:
		if _stagger_left <= 0.0:
			_think(delta)
		else:
			stop()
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
		visual.facing = atan2(-to.x, -to.z)


## Ducks behind low cover, or stands up again.
func set_crouching(crouching: bool) -> void:
	if crouching == _is_crouching:
		return
	_is_crouching = crouching
	visual.crouch = float(crouching)
	_shape.height = CROUCH_HEIGHT if crouching else size.y
	# The feet stay where they are.
	_collision.position.y = (_shape.height - size.y) / 2.0


func chest() -> Vector3:
	return _feet() + Vector3.UP * (0.65 if _is_crouching else 1.05)


func eye() -> Vector3:
	return _feet() + Vector3.UP * (_shape.height - 0.3)


## Whether a hit at [param at] is a headshot.
func is_head(at: Vector3) -> bool:
	var lowered: float = PersonVisual.CROUCH_DROP if _is_crouching else 0.0
	return at.y - _feet().y > _head_height - lowered


func muzzle() -> Vector3:
	var reach: Vector3 = Vector3(PersonVisual.GUN_SIDE, 0.0, -PersonVisual.GUN_REACH)
	reach = reach.rotated(Vector3.UP, visual.rotation.y)
	return _feet() + Vector3.UP * PersonVisual.GUN_HEIGHT + reach

# --- For subclasses ---


## One tick of decisions, only while standing.
func _think(_delta: float) -> void:
	pass


func _on_launched() -> void:
	pass


## A hit interrupted whatever was going on.
func _on_staggered() -> void:
	pass


## A velocity that replaces walking, or an infinite one.
func _controlled_velocity() -> Vector3:
	return Vector3.INF


func _feet() -> Vector3:
	return global_position + Vector3.DOWN * size.y / 2.0


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


## The nearest place people can walk, so nobody waits inside a wall.
func _on_street(at: Vector3) -> Vector3:
	var map: RID = get_world_3d().navigation_map
	at.y = _feet().y
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return at
	var found: Vector3 = NavigationServer3D.map_get_closest_point(map, at)
	# An empty map answers with its origin.
	return found if found != Vector3.ZERO else at

# --- Movement ---


func _walk(velocity: Vector3, delta: float) -> Vector3:
	var controlled: Vector3 = _controlled_velocity()
	if controlled.is_finite() and _stagger_left <= 0.0:
		return Vector3(controlled.x, velocity.y, controlled.z)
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
	return not _ray(global_position, to).is_empty()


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
		_bowl()
		_crash(_last_velocity.length() - velocity.length())
	_was_yanked = is_yanked
	if health.is_dead():
		return
	_rest_time = _rest_time + delta if on_ground and velocity.length() < REST_SPEED else 0.0
	if _rest_time > stats.number("get_up_s"):
		state = State.STANDING
		_fall_time = 0.0
		physics_material_override.friction = 0.0


## Knocks over everybody it flies into.
func _bowl() -> void:
	var speed: float = _last_velocity.length()
	if speed < BOWL_SPEED:
		return
	for body: Node3D in get_colliding_bodies():
		var other: Npc = body as Npc
		if other == null or other.state == State.LAUNCHED or other.health.is_dead():
			continue
		other.launch(_blamed())
		other.linear_velocity = _last_velocity * BOWL_SHARE + Vector3.UP * 3.0
		var at: Vector3 = other.chest()
		var tags: Array[String] = ["damage.impact", "damage.bowl"]
		other.health.apply(Damage.create(_blamed(), speed * BOWL_DAMAGE, at, Vector3.ZERO, tags))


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
	visual.flinch()
	if hit.amount >= stats.number("stagger_damage") and state == State.STANDING:
		_stagger_left = stats.number("stagger_s")
		_on_staggered()
	if Settings.flag("flashing_effects"):
		_flash_left = FLASH_S
		_set_overlay(true)


func _on_died(_hit: Damage) -> void:
	queue_free()


func _update_visual(delta: float) -> void:
	visual.is_launched = state == State.LAUNCHED
	visual.velocity = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	visual.animate(delta)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_set_overlay(false)


func _set_overlay(is_on: bool) -> void:
	var material: StandardMaterial3D = null
	if is_on:
		material = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for part: MeshInstance3D in visual.parts():
		part.material_overlay = material
