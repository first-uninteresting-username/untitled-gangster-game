class_name Damage
extends RefCounted
## One hit. Everything that hurts anything goes through [method deal] (SPEC.md section 13).

## What did it: "damage.ballistic", "weapon.shotgun", "hit.headshot", "context.air".
var tags: Array[String] = []

## Who gets the credit or the blame. May be null.
var source: Node3D = null

var amount: float = 0.0
var position: Vector3 = Vector3.ZERO

## In newton seconds, so heavy things move less.
var impulse: Vector3 = Vector3.ZERO


static func create(
	by: Node3D,
	how_much: float,
	at: Vector3,
	push: Vector3,
	with_tags: Array[String],
) -> Damage:
	var hit: Damage = Damage.new()
	hit.source = by
	hit.amount = how_much
	hit.position = at
	hit.impulse = push
	hit.tags = with_tags.duplicate()
	return hit


## Hurts and pushes [param target]. Returns whether it had health to lose.
static func deal(target: Node3D, hit: Damage) -> bool:
	var body: RigidBody3D = target as RigidBody3D
	if body != null:
		body.sleeping = false
		body.apply_central_impulse(hit.impulse)
	var health: Health = Health.of(target)
	return health != null and health.apply(hit)


func has_tag(query: String) -> bool:
	return Tags.any_match(tags, query)


func is_by_player() -> bool:
	return is_instance_valid(source) and source is PlayerBody
