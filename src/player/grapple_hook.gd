class_name GrappleHook
extends RefCounted
## The hook: finds a target under the crosshair, holds the rope and yanks light objects.
##
## [PlayerBody] owns it and applies the pull to itself, because that is player movement.

enum Kind {
	NONE,
	PULL,
	YANK,
	VEHICLE,
}

## Light objects and people. The hook pulls them to the player.
const YANK_GROUP: StringName = &"hook_yank"

## World geometry under the crosshair wins over a light object further away than this share of
## the assist angle.
const CENTER_ASSIST_SHARE: float = 0.4
## How far away the "too far" marker still appears, as a multiple of the range.
const FAR_SHARE: float = 2.5

const ASSIST_RINGS: int = 3
const ASSIST_RAYS_PER_RING: int = 8

## Assist skips surfaces that point up more than this. Aiming straight at them still works.
const ASSIST_MAX_FLOOR: float = 0.7

## A hit this close to the anchor is the anchor's own surface.
const ANCHOR_SLACK: float = 0.5

const YANK_HOLD_DISTANCE: float = 2.5
const YANK_ARRIVE_DISTANCE: float = 1.2
const YANK_MAX_S: float = 1.5
const YANK_POP_SPEED: float = 5.0


## What a shot would do right now.
class Target:
	extends RefCounted

	var kind: Kind = Kind.NONE
	var point: Vector3 = Vector3.ZERO
	var collider: Node3D = null

	## Something stands between the player and the point under the crosshair.
	var is_blocked: bool = false

	## Nothing is in range, but [member point] shows a surface that is only too far away.
	var is_too_far: bool = false


var target: Target = Target.new()

## What the rope holds now.
var attached: Kind = Kind.NONE

## Time until the hook can fire again.
var refire: float = 0.0

var _collider: Node3D = null
var _local_point: Vector3 = Vector3.ZERO
var _last_anchor: Vector3 = Vector3.ZERO
var _blocked_time: float = 0.0
var _yank_time: float = 0.0
var _values: MovementValues


func _init(values: MovementValues) -> void:
	_values = values


## Whether the rope is pulling the player.
func is_pulling() -> bool:
	return attached == Kind.PULL or attached == Kind.VEHICLE


## The light object on the rope, or null.
func yanked() -> Node3D:
	return _collider if attached == Kind.YANK and is_instance_valid(_collider) else null


func attach() -> void:
	attached = target.kind
	_collider = target.collider
	_local_point = _collider.global_transform.affine_inverse() * target.point
	_blocked_time = 0.0
	_yank_time = 0.0


func release() -> void:
	if attached == Kind.NONE:
		return
	attached = Kind.NONE
	_collider = null
	refire = _values.hook_refire_s


## The rope's far end. If its object is gone, this is where it was last.
func anchor() -> Vector3:
	if _has_collider():
		_last_anchor = _collider.global_transform * _local_point
	return _last_anchor


func anchor_velocity() -> Vector3:
	if not _has_collider():
		return Vector3.ZERO
	if _collider is Vehicle:
		return (_collider as Vehicle).velocity
	if _collider is RigidBody3D:
		return (_collider as RigidBody3D).linear_velocity
	return Vector3.ZERO


## Advances the rope. Returns false if it broke or finished.
func tick(player: PlayerBody, delta: float) -> bool:
	if not _has_collider():
		return false
	var hit: Dictionary = _ray(player, player.chest(), anchor())
	var is_blocked: bool = not hit.is_empty()
	if is_blocked:
		if hit["collider"] == _collider and attached != Kind.PULL:
			is_blocked = false
		elif (hit["position"] as Vector3).distance_to(anchor()) < ANCHOR_SLACK:
			is_blocked = false
	_blocked_time = _blocked_time + delta if is_blocked else 0.0
	if _blocked_time > _values.hook_blocked_s:
		return false
	return attached != Kind.YANK or _yank(player, delta)


## Updates [member target] from the player's view.
func aim(player: PlayerBody) -> void:
	_find_target(player)
	if target.kind != Kind.NONE:
		return
	var origin: Vector3 = player.view_origin()
	var end: Vector3 = origin - player.view_basis().z * _values.hook_range * FAR_SHARE
	var hit: Dictionary = _ray(player, origin, end)
	# Distant street would light the marker up all the time.
	if hit.is_empty() or (hit["normal"] as Vector3).y > ASSIST_MAX_FLOOR:
		return
	if player.chest().distance_to(hit["position"]) > _values.hook_range:
		target.is_too_far = true
		target.point = hit["position"]


func _find_target(player: PlayerBody) -> void:
	target = Target.new()
	var view: Basis = player.view_basis()
	var forward: Vector3 = -view.z
	var origin: Vector3 = player.view_origin()
	# In third person, ignore what is between the camera and the player.
	origin += forward * maxf((player.chest() - origin).dot(forward), 0.0)
	var assist: float = deg_to_rad(_values.hook_assist_deg)
	var center: Dictionary = _ray(player, origin, origin + forward * _values.hook_range)
	if not center.is_empty() and _kind_of(center["collider"]) != Kind.PULL:
		_take(player, center["position"], center["collider"])
		return
	var share: float = 1.0 if center.is_empty() else CENTER_ASSIST_SHARE
	var body: Node3D = _nearest_body(player, origin, forward, assist * share)
	if body != null:
		_take(player, body.global_position, body)
	elif not center.is_empty():
		_take(player, center["position"], center["collider"])
	else:
		_search_rings(player, origin, view, assist)


func _search_rings(player: PlayerBody, origin: Vector3, view: Basis, assist: float) -> void:
	for ring: int in ASSIST_RINGS:
		var angle: float = assist * (ring + 1) / ASSIST_RINGS
		var best: Dictionary = { }
		var best_distance: float = INF
		for i: int in ASSIST_RAYS_PER_RING:
			var around: float = TAU * i / ASSIST_RAYS_PER_RING
			var side: Vector3 = view.x * cos(around) + view.y * sin(around)
			var direction: Vector3 = -view.z * cos(angle) + side * sin(angle)
			var hit: Dictionary = _ray(player, origin, origin + direction * _values.hook_range)
			# Nobody who looks at the horizon wants the street in front of their feet.
			if hit.is_empty() or (hit["normal"] as Vector3).y > ASSIST_MAX_FLOOR:
				continue
			var distance: float = origin.distance_to(hit["position"])
			if distance < best_distance:
				best = hit
				best_distance = distance
		if not best.is_empty():
			_take(player, best["position"], best["collider"])
			return


## Returns the visible light object or vehicle closest to the crosshair.
func _nearest_body(player: PlayerBody, from: Vector3, forward: Vector3, limit: float) -> Node3D:
	var best: Node3D = null
	var best_angle: float = limit
	var tree: SceneTree = player.get_tree()
	var bodies: Array[Node] = tree.get_nodes_in_group(YANK_GROUP)
	bodies.append_array(tree.get_nodes_in_group(Vehicle.GROUP))
	for node: Node in bodies:
		var body: Node3D = node as Node3D
		var to: Vector3 = body.global_position - from
		if to.length() > _values.hook_range or to.angle_to(forward) >= best_angle:
			continue
		var hit: Dictionary = _ray(player, from, body.global_position)
		if hit.is_empty() or hit["collider"] == body:
			best = body
			best_angle = to.angle_to(forward)
	return best


## Aims from the player's chest at [param point]. Whatever is hit first becomes the target.
func _take(player: PlayerBody, point: Vector3, collider: Node3D) -> void:
	var from: Vector3 = player.chest()
	var hit: Dictionary = _ray(player, from, point + from.direction_to(point) * 0.1)
	if not hit.is_empty():
		var at: Vector3 = hit["position"]
		target.is_blocked = hit["collider"] != collider and at.distance_to(point) > ANCHOR_SLACK
		if target.is_blocked:
			point = at
			collider = hit["collider"]
	if from.distance_to(point) > _values.hook_range:
		return
	target.kind = _kind_of(collider)
	target.point = point
	target.collider = collider


func _yank(player: PlayerBody, delta: float) -> bool:
	var body: RigidBody3D = _collider as RigidBody3D
	_yank_time += delta
	var forward: Vector3 = -player.view_basis().z
	var to: Vector3 = player.eye() + forward * YANK_HOLD_DISTANCE - body.global_position
	body.sleeping = false
	if to.length() < YANK_ARRIVE_DISTANCE or _yank_time > YANK_MAX_S:
		# Hang in front of the player for a moment.
		body.linear_velocity = player.velocity + Vector3.UP * YANK_POP_SPEED
		return false
	body.linear_velocity = player.velocity + to.normalized() * _values.hook_yank_speed
	return true


func _has_collider() -> bool:
	return is_instance_valid(_collider) and _collider.is_inside_tree()


static func _kind_of(collider: Node3D) -> Kind:
	if collider.is_in_group(Vehicle.GROUP):
		return Kind.VEHICLE
	if collider is RigidBody3D and collider.is_in_group(YANK_GROUP):
		return Kind.YANK
	return Kind.PULL


static func _ray(player: PlayerBody, from: Vector3, to: Vector3) -> Dictionary:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = player.ignored_bodies()
	return player.get_world_3d().direct_space_state.intersect_ray(query)
