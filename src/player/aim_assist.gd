class_name AimAssist
extends RefCounted
## Helps to hit people: near misses bend onto them, taking aim pulls the view to the closest one,
## and on a controller the view then follows it. All of it scales with the "Aim assist" option.
##
## It never picks the head by itself. Aim high to get a headshot.

## The upper and lower end of what counts as the body, from the feet.
const LOW: float = 0.5
const HIGH: float = 1.5
const BODY_RADIUS: float = 0.35
const SNAP_RATE: float = 24.0

## Who is closest to the crosshair, or null, and the point on their body.
var target: Npc = null
var point: Vector3 = Vector3.ZERO

## Between the crosshair and the edge of the body, in radians. Zero on the body.
var angle: float = INF

var _snap_left: float = 0.0
var _was_aiming: bool = false
var _followed: Npc = null
var _last_direction: Vector3 = Vector3.ZERO


static func strength() -> float:
	return Settings.number("aim_assist")


## Finds the target and turns the view. Runs once per tick, before anything is shot.
func tick(body: PlayerBody, numbers: TuningGroup, real_delta: float) -> void:
	_find(body, numbers.number("assist_range"), deg_to_rad(numbers.number("assist_snap_deg")))
	if body.is_aiming and not _was_aiming:
		_snap_left = numbers.number("assist_snap_s")
	_was_aiming = body.is_aiming
	_snap_left -= real_delta
	if target == null or not body.is_aiming:
		_followed = null
		return
	var wanted: Vector3 = body.view_origin().direction_to(point)
	if _snap_left > 0.0 and angle > 0.0:
		_turn(body, -body.view_basis().z, wanted, (1.0 - exp(-SNAP_RATE * real_delta)) * strength())
	elif _followed == target and PlayerInput.is_gamepad:
		_turn(body, _last_direction, wanted, numbers.number("assist_follow") * strength())
	_followed = target
	_last_direction = body.view_origin().direction_to(point)


## Whether a shot now should bend to the target.
func bends(numbers: TuningGroup) -> bool:
	return target != null and angle <= deg_to_rad(numbers.number("assist_bend_deg")) * strength()


func _find(body: PlayerBody, reach: float, cone: float) -> void:
	target = null
	angle = INF
	if strength() <= 0.0:
		return
	var origin: Vector3 = body.view_origin()
	var forward: Vector3 = -body.view_basis().z
	for node: Node in body.get_tree().get_nodes_in_group(Npc.GROUP):
		var npc: Npc = node as Npc
		if npc == null or npc.health.is_dead() or npc.is_queued_for_deletion():
			continue
		var feet: Vector3 = npc.global_position + Vector3.DOWN * npc.size.y / 2.0
		var nearest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
			origin,
			origin + forward * reach,
			feet + Vector3.UP * LOW,
			feet + Vector3.UP * minf(HIGH, npc.eye().y - feet.y),
		)
		var to: Vector3 = nearest[1] - origin
		if to.length() > reach or to.dot(forward) <= 0.0:
			continue
		var off: float = maxf(to.angle_to(forward) - atan(BODY_RADIUS / to.length()), 0.0)
		if off > cone or off >= angle or not _is_visible(body, npc, nearest[1]):
			continue
		target = npc
		point = nearest[1]
		angle = off


func _is_visible(body: PlayerBody, npc: Npc, at: Vector3) -> bool:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(body.eye(), at)
	query.exclude = body.ignored_bodies()
	var hit: Dictionary = body.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit["collider"] == npc


static func _turn(body: PlayerBody, from: Vector3, to: Vector3, share: float) -> void:
	var yaw: float = wrapf(atan2(-to.x, -to.z) - atan2(-from.x, -from.z), -PI, PI)
	var pitch: float = asin(clampf(to.y, -1.0, 1.0)) - asin(clampf(from.y, -1.0, 1.0))
	body.yaw = wrapf(body.yaw + yaw * minf(share, 1.0), -PI, PI)
	body.pitch = clampf(
		body.pitch + pitch * minf(share, 1.0),
		-PlayerBody.MAX_PITCH,
		PlayerBody.MAX_PITCH,
	)
