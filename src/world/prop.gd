class_name Prop
extends RigidBody3D
## A physics object built from a content entry of type "prop".

## Props with this tag are light: the hook yanks them, and a fast player knocks them away.
const YANK_TAG: String = "hook.yank"

var content_id: String = ""


static func create(entry: Dictionary) -> Prop:
	var prop: Prop = Prop.new()
	prop.content_id = entry["id"]
	prop.mass = entry["mass_kg"]
	if Tags.any_match(ContentRegistry.tags_of(entry), YANK_TAG):
		prop.add_to_group(GrappleHook.YANK_GROUP)
	var size: Vector3 = Vector3(entry["size"][0], entry["size"][1], entry["size"][2])
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = _shape(entry["shape"], size)
	prop.add_child(collision)
	var visual: Node3D = Content.create_asset(entry["asset"])
	# Placeholders are stretched to the gameplay size. Real models are authored at theirs.
	var tags: Array[String] = ContentRegistry.tags_of(Content.get_entry(entry["asset"]))
	if Tags.any_match(tags, "asset.placeholder") and visual is MeshInstance3D:
		visual.scale = size / (visual as MeshInstance3D).get_aabb().size
	prop.add_child(visual)
	if entry.has("health"):
		var health: Health = Health.create(entry["health"])
		health.tags = ContentRegistry.tags_of(entry)
		health.died.connect(
			func(_hit: Damage) -> void:
				prop.queue_free(),
		)
		prop.add_child(health)
	return prop


static func _shape(kind: String, size: Vector3) -> Shape3D:
	match kind:
		"capsule":
			var capsule: CapsuleShape3D = CapsuleShape3D.new()
			capsule.height = size.y
			capsule.radius = size.x / 2.0
			return capsule
		"cylinder":
			var cylinder: CylinderShape3D = CylinderShape3D.new()
			cylinder.height = size.y
			cylinder.radius = size.x / 2.0
			return cylinder
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	return box
