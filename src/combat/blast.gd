class_name Blast
## An explosion: hurts and throws everything around a point that no wall protects.

const LIFT: float = 0.55
const MAX_TARGETS: int = 64

## Heavier things than a person fly less far.
const FULL_MASS_KG: float = 100.0


## The player is thrown too, which makes blasts a way to travel, and loses [param player_share] of
## the damage.
static func go(
	world: World3D,
	by: Node3D,
	at: Vector3,
	radius: float,
	amount: float,
	speed: float,
	tags: Array[String],
	player_share: float = 0.0,
) -> void:
	Events.exploded.emit(at, radius)
	Events.sound_made.emit(&"explosion", at)
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = radius
	query.shape = sphere
	query.transform.origin = at
	var done: Array[Node3D] = []
	for found: Dictionary in world.direct_space_state.intersect_shape(query, MAX_TARGETS):
		var target: Node3D = found["collider"] as Node3D
		if target == null or target is StaticBody3D or target in done:
			continue
		done.append(target)
		var center: Vector3 = target.global_position
		if target is PlayerBody:
			center = (target as PlayerBody).chest()
		if _is_shielded(world, at, center):
			continue
		var near: float = 1.0 - 0.7 * clampf(at.distance_to(center) / radius, 0.0, 1.0)
		var out: Vector3 = (at.direction_to(center) + Vector3.UP * LIFT).normalized()
		var player: PlayerBody = target as PlayerBody
		if player != null:
			player.push(out * speed * near)
			if player_share > 0.0:
				var own: float = amount * near * player_share
				Damage.deal(player, Damage.create(by, own, at, Vector3.ZERO, tags))
			continue
		var body: RigidBody3D = target as RigidBody3D
		if body == null:
			continue
		var push: Vector3 = out * speed * near * minf(body.mass, FULL_MASS_KG)
		Damage.deal(body, Damage.create(by, amount * near, center, push, tags))


## Only the level itself stops a blast.
static func _is_shielded(world: World3D, from: Vector3, to: Vector3) -> bool:
	var ignored: Array[RID] = []
	for i: int in 8:
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = ignored
		var hit: Dictionary = world.direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return false
		if hit["collider"] is StaticBody3D:
			return true
		ignored.append(hit["rid"])
	return false
