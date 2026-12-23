class_name Projectiles
extends Node3D
## Visible bullets that take time to arrive, from a fixed pool. The player can outrun, dodge and
## deflect them.

const GROUP: StringName = &"projectiles"
const POOL: int = 128
const LIFETIME_S: float = 2.5
const HOSTILE_COLOR: Color = Color(1.0, 0.35, 0.2)
const FRIENDLY_COLOR: Color = Color(0.35, 0.95, 1.0)

## Newton seconds per point of damage.
const PUSH: float = 3.0


class Shot:
	extends RefCounted

	var visual: MeshInstance3D
	var velocity: Vector3 = Vector3.ZERO
	var damage: float = 0.0
	var source: Node3D = null
	var tags: Array[String] = []
	var left: float = 0.0
	var ignored: Array[RID] = []


var _shots: Array[Shot] = []
var _hostile: StandardMaterial3D = _material(HOSTILE_COLOR)
var _friendly: StandardMaterial3D = _material(FRIENDLY_COLOR)


## Returns the pool in this scene, or null.
static func of(tree: SceneTree) -> Projectiles:
	return tree.get_first_node_in_group(GROUP) as Projectiles


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.09, 0.09, 0.8)
	for i: int in POOL:
		var shot: Shot = Shot.new()
		shot.visual = MeshInstance3D.new()
		shot.visual.mesh = mesh
		shot.visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shot.visual.hide()
		add_child(shot.visual)
		_shots.append(shot)


func _physics_process(delta: float) -> void:
	for shot: Shot in _shots:
		if shot.left > 0.0:
			_advance(shot, delta)


## Fires one bullet. When the pool is empty, the oldest bullet is reused.
func fire(
	from: Vector3,
	velocity: Vector3,
	damage: float,
	source: Node3D,
	tags: Array[String],
) -> void:
	var shot: Shot = _shots[0]
	for each: Shot in _shots:
		if each.left < shot.left:
			shot = each
		if shot.left <= 0.0:
			break
	shot.velocity = velocity
	shot.damage = damage
	shot.source = source
	shot.tags = tags.duplicate()
	shot.left = LIFETIME_S
	shot.ignored = []
	if source is CollisionObject3D:
		shot.ignored.append((source as CollisionObject3D).get_rid())
	shot.visual.material_override = _friendly if source is PlayerBody else _hostile
	_place(shot, from)
	shot.visual.reset_physics_interpolation()
	shot.visual.show()


## Sends every hostile bullet within [param reach] of [param at] toward [param target], as the
## player's own. Returns how many there were.
func deflect(
	at: Vector3,
	reach: float,
	target: Vector3,
	by: PlayerBody,
	damage_scale: float,
	speed_scale: float,
) -> int:
	var count: int = 0
	for shot: Shot in _shots:
		if shot.left <= 0.0 or shot.source == by:
			continue
		var from: Vector3 = shot.visual.global_position
		if from.distance_to(at) > reach:
			continue
		var speed: float = shot.velocity.length() * speed_scale
		var tags: Array[String] = ["damage.ballistic", "damage.deflect"]
		shot.left = 0.0
		fire(from, from.direction_to(target) * speed, shot.damage * damage_scale, by, tags)
		count += 1
	return count


func clear() -> void:
	for shot: Shot in _shots:
		_stop(shot)


func active_count() -> int:
	return _shots.filter(
		func(shot: Shot) -> bool:
			return shot.left > 0.0,
	).size()


func _advance(shot: Shot, delta: float) -> void:
	shot.left -= delta
	if shot.left <= 0.0:
		_stop(shot)
		return
	var from: Vector3 = shot.visual.global_position
	var to: Vector3 = from + shot.velocity * delta
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = shot.ignored
	query.hit_from_inside = true
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_place(shot, to)
		return
	_strike(shot, hit)
	_stop(shot)


func _strike(shot: Shot, hit: Dictionary) -> void:
	var target: Node3D = hit["collider"]
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player != null and player.vehicle != null and target == player.vehicle:
		# Riding is no protection.
		target = player
	var source: Node3D = shot.source if is_instance_valid(shot.source) else null
	var push: Vector3 = shot.velocity.normalized() * shot.damage * PUSH
	var damage: Damage = Damage.create(source, shot.damage, hit["position"], push, shot.tags)
	if not Damage.deal(target, damage) and Health.of(target) == null:
		Events.surface_hit.emit(hit["position"], hit["normal"])


func _stop(shot: Shot) -> void:
	shot.left = 0.0
	shot.source = null
	shot.visual.hide()


static func _place(shot: Shot, at: Vector3) -> void:
	var direction: Vector3 = shot.velocity.normalized()
	var up: Vector3 = Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	shot.visual.global_transform = Transform3D(Basis.looking_at(direction, up), at)


static func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
